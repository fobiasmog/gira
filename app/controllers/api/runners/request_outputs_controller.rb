# The output of requests, as the calling runner's workers send it (spec
# run-logs, "Send output"; add-change-run-log design.md, decisions 4 and 6).
#
# create: a batch { stream:, lines: [{ seq:, text: }] } for a request taken
# by an agent the runner holds a live lease of, whatever the state of the
# request and of its change, so that lines printed after the request was
# finished, cancelled or handed on still reach it. Any other request is a
# 404. A batch that is not a stream's UUID and a list of at most BATCH_LIMIT
# numbered text lines is a 422 and adds nothing. Answers how many of its
# lines were added (none for a batch sent again) and whether the output was
# cut at its cap.
class Api::Runners::RequestOutputsController < Api::Runners::BaseController
  BATCH_LIMIT = 1_000
  STREAM_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
  SEQ_LIMIT = 2**31 - 1

  def create
    change_request = ChangeRequest.find(params[:id])
    raise ActiveRecord::RecordNotFound unless change_request.taken_by_id && Current.runner.leases.live.exists?(agent_id: change_request.taken_by_id)

    fields = batch_errors
    return render_error(:unprocessable_content, :validation_failed, fields:) if fields.any?

    lines = params[:lines].map { |line| { seq: line[:seq], text: line[:text] } }
    received = change_request.add_output!(stream: params[:stream].downcase, lines:)
    render json: { received:, cut: change_request.output_cut }
  end

  private
    def batch_errors
      stream = params[:stream]
      lines = params[:lines]
      fields = {}
      fields[:stream] = [ "must be a UUID" ] unless stream.is_a?(String) && STREAM_FORMAT.match?(stream)
      if !lines.is_a?(Array) || !lines.all? { |line| numbered_text?(line) }
        fields[:lines] = [ "must be a list of lines, each with a positive integer seq and a text" ]
      elsif lines.size > BATCH_LIMIT
        fields[:lines] = [ "must hold at most #{BATCH_LIMIT} lines" ]
      end
      fields
    end

    def numbered_text?(line)
      line.is_a?(ActionController::Parameters) && line[:seq].is_a?(Integer) && line[:seq].between?(1, SEQ_LIMIT) && line[:text].is_a?(String)
    end
end
