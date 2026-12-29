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
  # The results of tool calls wait in a queue of their own, and go in the
  # batches of their request's lines, or alone (spec agent-worker, "Unsent
  # tool results"; add-tool-results-to-run-log design.md, decision 5): at
  # most RESULTS_PER_BATCH a batch, stopping once they reach
  # RESULTS_BATCH_SIZE characters. At most results_limit characters of
  # results wait, and the oldest results are dropped beyond that; results
  # never cause a line to be dropped, nor lines a result.
  #
  # Readings of the run's context wait in a third queue (spec agent-worker,
  # "Send context readings"; context-window-tracking design.md, decision 4),
  # numbered per request like lines, and go in their request's batches, or
  # alone: at most READINGS_PER_BATCH a batch. At most readings_limit
  # readings wait, and the oldest are dropped beyond that, never a line or a
  # result for them.
  #
  # stop sends what still waits once, waits for that at most the seconds it
  # is given, and ends the thread.
  class OutputSender
    BATCH_LIMIT = 1_000
    LIMIT = 5_000
    RESULTS_PER_BATCH = 100
    RESULTS_BATCH_SIZE = 1_000_000
    RESULTS_LIMIT = 5_000_000
    READINGS_PER_BATCH = 100
    READINGS_LIMIT = 1_000

    attr_reader :stream

    def initialize(api:, secret:, interval: 2, backoff: 2, backoff_max: 30, limit: LIMIT, results_limit: RESULTS_LIMIT, readings_limit: READINGS_LIMIT)
      @api = api
      @secret = secret
      @interval = interval
      @backoff = backoff
      @backoff_max = backoff_max
      @limit = limit
      @results_limit = results_limit
      @readings_limit = readings_limit
      @stream = SecureRandom.uuid
      @seqs = Hash.new(0)
      @reading_seqs = Hash.new(0)
      @readings = []
      @readings_sending = 0
      @waiting = []
      @sending = 0
      @results = []
      @results_size = 0
      @results_sending = 0
      @stopping = false
      @mutex = Mutex.new
      @lines_added = ConditionVariable.new
      @stopped = ConditionVariable.new
    end

    def start
      @thread = Thread.new { run }
      self
    end

    # Queues a line printed for the request with request_id, with the id of
    # the tool call it shows, if any; never waits for Goalner.
    def call(request_id, text, call_id = nil)
      text = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      @mutex.synchronize do
        @waiting << [ request_id, @seqs[request_id] += 1, text, call_id ]
        @waiting.shift while @waiting.any? && @waiting.size + @sending > @limit
        @lines_added.signal
      end
    end

    # Queues the result of a tool call of the request with request_id,
    # already cut and with its secrets hidden; never waits for Goalner.
    def result(request_id, call_id, text, error:, cut:)
      text = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      @mutex.synchronize do
        @results << [ request_id, call_id, text, error, cut ]
        @results_size += text.length
        @results_size -= @results.shift[2].length while @results.any? && @results_size + @results_sending > @results_limit
        @lines_added.signal
      end
    end

    # Queues a reading of the run's context for the request with request_id
    # (a GoalnerWorker::ContextReading); never waits for Goalner.
    def reading(request_id, reading)
      @mutex.synchronize do
        @readings << [ request_id, reading.to_batch(@reading_seqs[request_id] += 1) ]
        @readings.shift while @readings.any? && @readings.size + @readings_sending > @readings_limit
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
          batches.each { |request_id, (lines, results, readings)| deliver(request_id, lines, results, readings) }
          rest_until(began + @interval)
        end
      end

      # Waits for lines, results or readings, and takes, per request, the
      # first BATCH_LIMIT waiting lines, in the order the requests' lines
      # were printed, its first waiting results, as many as fit, and its
      # first READINGS_PER_BATCH readings: request id => [lines, results,
      # readings]. Empty only when stopping with nothing waiting.
      def take_batches
        @mutex.synchronize do
          @lines_added.wait(@mutex) while @waiting.empty? && @results.empty? && @readings.empty? && !@stopping
          batches = Hash.new { |hash, key| hash[key] = [ [], [], [] ] }
          @waiting.reject! do |line|
            lines = batches[line.first].first
            lines.size < BATCH_LIMIT && lines << line
          end
          sizes = Hash.new(0)
          @results.reject! do |result|
            results = batches[result.first][1]
            next false if results.size >= RESULTS_PER_BATCH || sizes[result.first] >= RESULTS_BATCH_SIZE

            sizes[result.first] += result[2].length
            results << result
          end
          @readings.reject! do |reading|
            readings = batches[reading.first][2]
            readings.size < READINGS_PER_BATCH && readings << reading
          end
          @sending += batches.sum { |_, (lines, _)| lines.size }
          @readings_sending += batches.sum { |_, (_, _, readings)| readings.size }
          taken = sizes.values.sum
          @results_size -= taken
          @results_sending += taken
          batches
        end
      end

      # Sends a batch until Goalner takes or refuses it, or once more after
      # the worker began to stop.
      def deliver(request_id, lines, results, readings)
        wait = @backoff
        loop do
          last_try = stopping?
          break unless post(request_id, lines, results, readings) == :again
          break if last_try

          rest_until(monotonic + wait)
          wait = [ wait * 2, @backoff_max ].min
        end
      ensure
        @mutex.synchronize do
          @sending -= lines.size
          @results_sending -= results.sum { |result| result[2].length }
          @readings_sending -= readings.size
        end
      end

      def post(request_id, lines, results, readings)
        body = { stream: @stream, lines: lines.map { |_, seq, text, call_id| { seq:, text:, call_id: }.compact } }
        body[:results] = results.map { |_, call_id, text, error, cut| { call_id:, text:, error:, cut: } } if results.any?
        body[:readings] = readings.map(&:last) if readings.any?
        response = @api.post("/api/runner/requests/#{request_id}/output", token: @secret, body:)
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
