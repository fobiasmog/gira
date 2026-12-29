require "time"

module GoalnerWorker
  # One reading of how full a run's context was after a model turn (spec
  # agent-worker, "Context readings from the run"; spec context-usage,
  # "Context readings"; context-window-tracking design.md, decision 2), in
  # the shape every provider's reader gives and Goalner keeps: when, the
  # provider, model and effort as plain values, the tokens in the context,
  # and the window in tokens, or nil while it is not known.
  ContextReading = Data.define(:at, :provider, :model, :effort, :tokens, :window) do
    # The reading as a batch sends it (spec context-usage, "Send context
    # readings"), numbered by the sender.
    def to_batch(seq)
      { seq:, read_at: at.utc.iso8601(3), provider:, model:, effort:, tokens:, window: }
    end
  end

  # Readers turn the output of an agent's CLI into ContextReadings. Each
  # takes every parsed message of a run with read(message), and answers a
  # reading or nil; windows maps the models it learned a window for to that
  # window, and outlives runs. A reader for another provider's CLI
  # implements the same, and nothing after it changes.
  module ContextReaders
    # Claude Code's stream-json output (context-window-tracking design.md,
    # decisions 1 and 3):
    # - the init message names the run's effort, or none;
    # - each turn of the run's own conversation, an assistant message with
    #   no parent_tool_use_id, gives one reading, however many messages it
    #   comes in (they share message.id): the input, cache-creation and
    #   cache-read tokens of its usage, at its timestamp;
    # - the result message names each model's contextWindow in modelUsage.
    #   The window goes on later readings of that model, and when the run's
    #   last reading had none, read answers that reading again with the
    #   window, at the time of the result.
    # A message without the fields it needs gives no reading.
    class ClaudeCode
      PROVIDER = "anthropic".freeze
      USAGE = %w[input_tokens cache_creation_input_tokens cache_read_input_tokens].freeze

      attr_reader :windows

      def initialize(windows: {}, clock: -> { Time.now })
        @windows = windows
        @clock = clock
        start_run
      end

      # Forgets the turns, effort and last reading of the run before.
      def start_run
        @turns = Set.new
        @effort = nil
        @last = nil
      end

      def read(message)
        return unless message.is_a?(Hash)

        case message["type"]
        when "system" then init(message)
        when "assistant" then turn(message)
        when "result" then result(message)
        end
      end

      private
        def init(message)
          @effort = label(message["effort"]) if message["subtype"] == "init"
          nil
        end

        def turn(message)
          return if message["parent_tool_use_id"]

          body = message["message"]
          return unless body.is_a?(Hash)

          id, model, usage = body.values_at("id", "model", "usage")
          return unless id.is_a?(String) && label(model) && usage.is_a?(Hash) && USAGE.all? { |key| usage[key].is_a?(Integer) && usage[key] >= 0 }
          return unless @turns.add?(id)

          @last = ContextReading.new(at: time(message["timestamp"]), provider: PROVIDER, model:, effort: @effort,
            tokens: USAGE.sum { |key| usage[key] }, window: @windows[model])
        end

        def result(message)
          usage = message["modelUsage"]
          if usage.is_a?(Hash)
            usage.each do |model, facts|
              window = facts["contextWindow"] if facts.is_a?(Hash)
              @windows[model] = window if label(model) && window.is_a?(Integer) && window.positive?
            end
          end
          return unless @last && @last.window.nil? && (window = @windows[@last.model])

          @last = @last.with(window:, at: time(message["written_at"]))
        end

        def label(value) = (value if value.is_a?(String) && !value.empty?)

        def time(value)
          value.is_a?(String) ? Time.iso8601(value) : @clock.call
        rescue ArgumentError
          @clock.call
        end
    end
  end
end
