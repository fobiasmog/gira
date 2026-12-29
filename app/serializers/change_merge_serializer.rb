# JSON for a merge of a change (spec change-merges, "Merge in change
# responses"): into which branch and how, its state, who asked for it and
# when, the request it waits for or waited for, if any
# (bug-with-conflicts-resolving design.md, decision 5), when it ended, the
# commit a merge that is done brought the target branch to, or null when there
# was nothing to merge, and why a failed one failed.
#
# users: the users it names, by id, with what their cards need, where the
# caller loaded them for many merges at once.
class ChangeMergeSerializer
  # The latest merge of each of changes that has one, by change id, in one
  # query.
  def self.latest_for(changes)
    ids = changes.map(&:id)
    ChangeMerge.where(id: ChangeMerge.where(change_id: ids).group(:change_id).select("MAX(id)")).index_by(&:change_id)
  end

  def initialize(merge, users: nil)
    @merge = merge
    @users = users || User.where(id: merge.requested_by_id).includes(:agent, avatar_attachment: :blob).index_by(&:id)
  end

  def as_json(*)
    { id: @merge.id, target_branch: @merge.target_branch, strategy: @merge.strategy, state: @merge.state,
      requested_by: UserSerializer.new(@users.fetch(@merge.requested_by_id)).card,
      request_id: @merge.change_request_id, created_at: @merge.created_at, finished_at: @merge.finished_at, commit: @merge.commit_sha, failure: }
  end

  # For the runner that takes it: what its worker needs to do it.
  def for_runner
    change = @merge.change
    { id: @merge.id, target_branch: @merge.target_branch, strategy: @merge.strategy, branch: change.workspace.branch,
      change: { id: change.id, name: change.name }, project: { id: change.project.id, short_name: change.project.short_name } }
  end

  private
    def failure
      return unless @merge.failure_reason

      { reason: @merge.failure_reason, files: @merge.failure_files, detail: @merge.failure_detail }
    end
end
