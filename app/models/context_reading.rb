# One reading of how full an agent's context was while it worked on a
# request (spec context-usage, "Context readings"; context-window-tracking
# design.md, decisions 2 and 5): when it was taken, the provider, model and
# effort as the worker sent them, the tokens in the context, and the window
# in tokens, or nil when it was not known. stream is the worker process that
# sent it and seq its number there. Added by ChangeRequest#add_output! only,
# and deleted with the request.
class ContextReading < ApplicationRecord
  belongs_to :change_request
  belongs_to :change

  # The current context of each of changes whose agent is on it, by change
  # id (spec context-usage, "Current context of a change";
  # context-window-tracking design.md, decision 6): the latest reading of
  # the requests its agent took since its stint began, in one query.
  def self.current_for(changes)
    ids = changes.select(&:agent_on?).map(&:id)
    return {} if ids.empty?

    joins(:change_request, :change).where(change_id: ids)
      .where("change_requests.taken_by_id = changes.agent_id AND change_requests.taken_at >= changes.agent_taken_at")
      .select("DISTINCT ON (context_readings.change_id) context_readings.*")
      .order(Arel.sql("context_readings.change_id, context_readings.read_at DESC, context_readings.id DESC"))
      .index_by(&:change_id)
  end

  # The last reading of each of the requests with request_ids, by request id
  # (spec context-usage, "Context at the end of a request"), in one query.
  def self.last_per_request(request_ids)
    return {} if request_ids.empty?

    where(change_request_id: request_ids).select("DISTINCT ON (context_readings.change_request_id) context_readings.*")
      .order(Arel.sql("context_readings.change_request_id, context_readings.read_at DESC, context_readings.id DESC"))
      .index_by(&:change_request_id)
  end

  # The reading as change responses carry it (spec context-usage, "Context
  # in the API document").
  def as_api
    { provider:, model:, effort:, tokens:, window: window_tokens, read_at: }
  end
end
