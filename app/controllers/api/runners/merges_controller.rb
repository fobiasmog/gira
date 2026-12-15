# Merges of changes, as the calling runner's workers do them (spec
# change-merges, "Take a merge" and "Outcome of a merge"; spec agent-runners,
# "Merge endpoints of runners"; merge-to-main-button design.md, decision 4).
# A runner needs no lease for them: the agent of an archived change is free.
#
# - claim: the runner's next merge, or none; always 200, with {merge: null}
#   for none. A merge it took and never finished is returned again.
# - finish: ends a merge it took, as done with the commit the target branch
#   is at, if any, or as failed with a reason, files and a text. A merge of
#   a change whose workspace is on another runner is a 404.
class Api::Runners::MergesController < Api::Runners::BaseController
  def claim
    merge = ChangeMerge.take!(runner: Current.runner)
    render json: { merge: (ChangeMergeSerializer.new(merge).for_runner if merge) }
  end

  def finish
    merge = ChangeMerge.joins(change: :workspace).where(workspaces: { runner_id: Current.runner.id }).find(params[:id])
    merge.finish!(outcome: params[:outcome].to_s, commit: text(:commit), reason: text(:reason), files: files, detail: text(:detail))
    render json: { id: merge.id, state: merge.state }
  end

  private
    # A text, or nil for anything else.
    def text(name) = params[name].then { |value| value if value.is_a?(String) }

    def files = Array(params[:files]).grep(String)
end
