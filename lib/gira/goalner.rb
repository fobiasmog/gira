require_relative "../goalner_worker/address"
require_relative "../goalner_worker/api"
require_relative "error"

module Gira
  # Goalner as bin/gira reaches it: the address in GOALNER_URL and a personal
  # API token in GOALNER_TOKEN, which acts as the person (spec gira-cli,
  # "Goalner address and token"). Every answer but a success ends the command
  # with Goalner's reason; the token is never printed.
  class Goalner
    USER_AGENT = "gira".freeze
    TOKEN_HELP = "Create a read-write personal API token in Goalner, under Settings, API tokens, and set GOALNER_TOKEN to it.".freeze

    attr_reader :url

    # From the environment, before any request: the address is checked as
    # bin/sync-specs checks it.
    def self.from_env(env)
      url = GoalnerWorker::Address.check!(env["GOALNER_URL"])
      token = env["GOALNER_TOKEN"].to_s.strip
      raise Error, "GOALNER_TOKEN is not set. #{TOKEN_HELP}" if token.empty?

      new(url, token)
    rescue GoalnerWorker::Address::Invalid => error
      raise Error, error.message
    end

    def initialize(url, token)
      @url = url
      @token = token
      @api = GoalnerWorker::Api.new(url, user_agent: USER_AGENT)
    end

    def get(path) = call(:get, path)
    def post(path, body) = call(:post, path, body:)

    private
      # The JSON of a successful answer.
      def call(method, path, body: nil)
        response = body ? @api.public_send(method, path, token: @token, body:) : @api.public_send(method, path, token: @token)
        return response.json if response.ok?

        raise Error, refusal(response)
      rescue GoalnerWorker::Api::Unreachable => error
        raise Error, "Goalner at #{@url} cannot be reached (#{error.message})."
      end

      def refusal(response)
        case [ response.status, response.error_code ]
        in [ 401, _ ] then "Goalner rejected GOALNER_TOKEN: it is unknown, expired or revoked. #{TOKEN_HELP}"
        in [ 403, "insufficient_scope" ] then "GOALNER_TOKEN is read-only, and this needs a read-write token. #{TOKEN_HELP}"
        in [ 403, "personal_token_only" ] then "GOALNER_TOKEN is not a person's own API token. #{TOKEN_HELP}"
        in [ 429, _ ] then "Goalner refused further requests for now (rate limited): try again in a minute."
        else "Goalner answered HTTP #{response.status}#{reason(response)}."
        end
      end

      # Goalner's message and field errors, if it gave any.
      def reason(response)
        error = response.json.is_a?(Hash) ? response.json["error"] : nil
        return "" unless error.is_a?(Hash)

        fields = (error["fields"] || {}).flat_map { |_field, messages| Array(messages) }
        ": #{[ error['message'], *fields ].compact.join(' ')}"
      end
  end
end
