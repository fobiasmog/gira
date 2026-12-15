# The output of requests, as the calling runner's workers send it (spec
# run-logs, "Send output"; add-change-run-log design.md, decisions 4 and 6).
#
# create: a batch { stream:, lines: [{ seq:, text:, call_id: }], results:
# [{ call_id:, text:, error:, cut: }] } for a request taken by an agent the
# runner holds a live lease of, whatever the state of the request and of its
# change, so that lines printed after the request was finished, cancelled or
# handed on still reach it. Any other request is a 404. A line's call_id,
# naming the tool call it shows, and results are optional
# (add-tool-results-to-run-log design.md, decision 7). A batch that is not a
# stream's UUID, a list of at most BATCH_LIMIT numbered text lines, each with
# at most one call id, and at most RESULTS_LIMIT results, each with a call id
# and a text, is a 422 and adds nothing. Answers how many of its lines and
# results were added (none for a batch sent again), whether the output was
# cut at its cap, and whether the results were.
class Api::Runners::RequestOutputsController < Api::Runners::BaseController
  BATCH_LIMIT = 1_000
  RESULTS_LIMIT = 100
  STREAM_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
  SEQ_LIMIT = 2**31 - 1

  def create
    change_request = ChangeRequest.find(params[:id])
    raise ActiveRecord::RecordNotFound unless change_request.taken_by_id && Current.runner.leases.live.exists?(agent_id: change_request.taken_by_id)

    fields = batch_errors
    return render_error(:unprocessable_content, :validation_failed, fields:) if fields.any?

    lines = params[:lines].map { |line| { seq: line[:seq], text: line[:text], call_id: line[:call_id] } }
    results = Array(params[:results]).map { |result| { call_id: result[:call_id], text: result[:text], error: result[:error] == true, cut: result[:cut] == true } }
    received = change_request.add_output!(stream: params[:stream].downcase, lines:, results:)
    render json: { received: received.lines, cut: change_request.output_cut, results_received: received.results, results_cut: change_request.results_cut }
  end

  private
    def batch_errors
      stream = params[:stream]
      lines = params[:lines]
      fields = {}
      fields[:stream] = [ "must be a UUID" ] unless stream.is_a?(String) && STREAM_FORMAT.match?(stream)
      if !lines.is_a?(Array) || !lines.all? { |line| numbered_text?(line) }
        fields[:lines] = [ "must be a list of lines, each with a positive integer seq, a text and at most one call id" ]
      elsif lines.size > BATCH_LIMIT
        fields[:lines] = [ "must hold at most #{BATCH_LIMIT} lines" ]
      end
      results_error = self.results_error
      fields[:results] = [ results_error ] if results_error
      fields
    end

    def results_error
      results = params[:results]
      return if results.nil?
      return "must be a list of results, each with a call id, a text, and error and cut as true or false" unless results.is_a?(Array) && results.all? { |result| result?(result) }

      "must hold at most #{RESULTS_LIMIT} results" if results.size > RESULTS_LIMIT
    end

    def numbered_text?(line)
      line.is_a?(ActionController::Parameters) && line[:seq].is_a?(Integer) && line[:seq].between?(1, SEQ_LIMIT) && line[:text].is_a?(String) &&
        (line[:call_id].nil? || call_id?(line[:call_id]))
    end

    def result?(result)
      result.is_a?(ActionController::Parameters) && call_id?(result[:call_id]) && result[:text].is_a?(String) &&
        [ nil, true, false ].include?(result[:error]) && [ nil, true, false ].include?(result[:cut])
    end

    def call_id?(call_id) = call_id.is_a?(String) && RequestToolResult::CALL_ID_FORMAT.match?(call_id)
end
