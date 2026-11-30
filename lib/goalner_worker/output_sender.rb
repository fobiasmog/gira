require "securerandom"
require_relative "api"

module GoalnerWorker
  # Sends the lines the worker prints for requests to Goalner, as their
  # output (spec agent-worker, "Send the output to Goalner"; spec run-logs,
  # "Send output"; add-change-run-log design.md, decisions 3 and 4), from a
  # thread of its own, so that a slow or unreachable Goalner never holds up
  # a run. It shares only its queue with the worker's thread.
  #
  # Lines are numbered per request in the stream of this process, and wait
  # in the order they were printed. Every interval, the waiting lines of each
  # request, at most BATCH_LIMIT, go as one batch. A batch Goalner cannot
  # take now (unreachable, HTTP 429 or a server error) is sent again after a
  # wait that doubles from backoff to backoff_max, before any later line; a
  # batch Goalner refuses (HTTP 404, or any other client error) is dropped.
  # At most limit lines wait, and the oldest are dropped beyond that.
  #
  # stop sends what still waits once, waits for that at most the seconds it
  # is given, and ends the thread.
  class OutputSender
    BATCH_LIMIT = 1_000
    LIMIT = 5_000

    attr_reader :stream

    def initialize(api:, secret:, interval: 2, backoff: 2, backoff_max: 30, limit: LIMIT)
      @api = api
      @secret = secret
      @interval = interval
      @backoff = backoff
      @backoff_max = backoff_max
      @limit = limit
      @stream = SecureRandom.uuid
      @seqs = Hash.new(0)
      @waiting = []
      @sending = 0
      @stopping = false
      @mutex = Mutex.new
      @lines_added = ConditionVariable.new
      @stopped = ConditionVariable.new
    end

    def start
      @thread = Thread.new { run }
      self
    end

    # Queues a line printed for the request with request_id; never waits
    # for Goalner.
    def call(request_id, text)
      text = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      @mutex.synchronize do
        @waiting << [ request_id, @seqs[request_id] += 1, text ]
        @waiting.shift while @waiting.any? && @waiting.size + @sending > @limit
        @lines_added.signal
      end
    end

    def stop(seconds)
      return unless @thread

      @mutex.synchronize do
        @stopping = true
        @lines_added.broadcast
        @stopped.broadcast
      end
      @thread.kill unless @thread.join(seconds)
      @thread = nil
    end

    private
      # Until stopped with nothing waiting: a batch per request, then a rest
      # until the interval since the round began is over.
      def run
        until (batches = take_batches).empty?
          began = monotonic
          batches.each { |request_id, lines| deliver(request_id, lines) }
          rest_until(began + @interval)
        end
      end

      # Waits for lines, and takes the first BATCH_LIMIT waiting lines of
      # each request, in the order the requests' lines were printed. Empty
      # only when stopping with nothing waiting.
      def take_batches
        @mutex.synchronize do
          @lines_added.wait(@mutex) while @waiting.empty? && !@stopping
          batches = Hash.new { |hash, key| hash[key] = [] }
          @waiting.reject! do |line|
            batch = batches[line.first]
            batch.size < BATCH_LIMIT && batch << line
          end
          @sending += batches.sum { |_, lines| lines.size }
          batches
        end
      end

      # Sends a batch until Goalner takes or refuses it, or once more after
      # the worker began to stop.
      def deliver(request_id, lines)
        wait = @backoff
        loop do
          last_try = stopping?
          break unless post(request_id, lines) == :again
          break if last_try

          rest_until(monotonic + wait)
          wait = [ wait * 2, @backoff_max ].min
        end
      ensure
        @mutex.synchronize { @sending -= lines.size }
      end

      def post(request_id, lines)
        response = @api.post("/api/runner/requests/#{request_id}/output", token: @secret,
          body: { stream: @stream, lines: lines.map { |_, seq, text| { seq:, text: } } })
        response.server_error? || response.status == 429 ? :again : :done
      rescue Api::Unreachable
        :again
      end

      def rest_until(deadline)
        @mutex.synchronize do
          while !@stopping && (left = deadline - monotonic).positive?
            @stopped.wait(@mutex, left)
          end
        end
      end

      def stopping? = @mutex.synchronize { @stopping }

      def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
