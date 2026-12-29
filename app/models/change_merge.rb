# A merge of a change's branch into another branch (spec change-merges;
# merge-to-main-button design.md, decisions 1 to 4), done by the runner whose
# machine has the branch. It is waiting until that runner takes it, then
# running, then done, failed or cancelled. Waiting and running merges are
# open, and a change has at most one open merge, which the partial unique
# index backs.
#
# Once the latest merge went into the change's base branch, or found that the
# branch is gone, nothing is left to merge, and no other merge can be asked
# for (#nothing_left; merged-branch-is-showing-merge-button design.md,
# decisions 1 to 3), until an agent works on the change again. The client is
# told (Change#left_to_merge?).
#
# Only people ask for merges, from a signed-in session, and only of an open
# change whose specs are archived and that no agent is working on
# (merge-conflict-agent-communications design.md, decision 2).
#
# Resolving the conflicts of a failed merge asks the agent for it and asks
# for the merge again (#resolve!; bug-with-conflicts-resolving design.md,
# decisions 1 and 2). That merge is linked to the agent's reply request
# (change_request) and waits for it: it can be taken once the request is
# done, and is cancelled when it ends in any other way
# (ChangeRequest#close!). Merges asked for together with an archive request,
# when that was possible, are linked to it in the same way
# (change-final-step-buttons design.md, decision 2). No other merge is linked
# to a request.
#
# Asking runs under the project's lock, as asking for a step does. Refusals
# raise ActiveRecord::RecordInvalid with the errors on the merge.
class ChangeMerge < ApplicationRecord
  STRATEGIES = %w[squash merge rebase].freeze
  STATES = %w[waiting running done failed cancelled].freeze
  OPEN_STATES = %w[waiting running].freeze
  OUTCOMES = %w[done failed].freeze
  # Why a merge failed, as its runner reports it (spec change-merges,
  # "Outcome of a merge").
  FAILURE_REASONS = %w[conflict target_missing branch_missing uncommitted target_in_use error].freeze
  # What is kept of a failure: this many file paths, each of so many
  # characters, and so many characters of text.
  FILES_LIMIT = 100
  FILE_LENGTH = 1_000
  DETAIL_LENGTH = 2_000
  COMMIT_FORMAT = /\A\h{40}\z/
  TARGET_LIMIT = 255
  # The names git takes for a branch (git check-ref-format), so that a runner
  # can never read one as an option or a revision expression.
  TARGET_FORMAT = %r{\A
    (?!-|/|HEAD\z|@\z)
    (?!.*(?:\.\.|//|@\{|/\z|\.\z))
    (?!(?:.*/)?\.)
    (?!.*\.lock(?:/|\z))
    [^\p{Cntrl}\ ~^:?*\[\\]+
  \z}x

  belongs_to :change
  # The request the merge waits for: the reply request that resolves the
  # conflicts of the merge before it, or the archive request it was asked for
  # with, before archiving and merging were separate steps.
  belongs_to :change_request, optional: true
  belongs_to :requested_by, class_name: "User"
  belongs_to :cancelled_by, class_name: "User", optional: true

  scope :unfinished, -> { where(state: OPEN_STATES) }
  scope :waiting, -> { where(state: "waiting") }
  scope :running, -> { where(state: "running") }
  scope :startable, -> {
    where.not(change_id: ChangeRequest.taken.select(:change_id))
      .and(where(change_request_id: nil).or(where.not(change_request_id: ChangeRequest.unfinished.select(:id))))
  }

  normalizes :target_branch, with: ->(branch) { branch.strip }
  normalizes :commit_sha, with: ->(commit) { commit.downcase }

  validates :strategy, inclusion: { in: STRATEGIES }
  validates :state, inclusion: { in: STATES }
  validates :target_branch, presence: true, length: { maximum: TARGET_LIMIT }, format: { with: TARGET_FORMAT, allow_blank: true }
  validate :not_into_itself, on: :create
  validates :commit_sha, format: { with: COMMIT_FORMAT }, allow_nil: true
  validates :failure_reason, inclusion: { in: FAILURE_REASONS }, if: -> { state == "failed" }

  # Asks to merge the branch of change into target_branch as by (spec
  # change-merges, "Ask for a merge", "Nothing left to merge" and "Merges that
  # cannot be done"). Every refusal is reported at once.
  def self.ask!(change:, strategy:, target_branch:, by:)
    change.project.with_lock do
      change.reload
      merge = new(change:, strategy: strategy.to_s, target_branch: target_branch.to_s, requested_by: by)
      merge.check_askable
      raise ActiveRecord::RecordInvalid, merge if merge.errors.any?

      merge.tap(&:save!)
    end
  end

  # The merge runner does next, or nil (spec change-merges, "Take a merge";
  # design.md, decision 4), of the changes whose workspace it recorded: the
  # one it took and has not finished, as after a crash, or else the oldest
  # waiting one that can start, which is then running. One waits while an
  # agent has taken a request of its change, or while the request it is
  # linked to is open (spec change-merges, "Merges wait for the agent"). It
  # needs only the branch, so its change may be archived meanwhile.
  def self.take!(runner:)
    transaction do
      mine = joins(change: :workspace).where(workspaces: { runner_id: runner.id })
      mine.running.order(:taken_at, :id).first ||
        mine.waiting.startable.order(:created_at, :id).lock("FOR UPDATE OF change_merges").first&.tap do |merge|
          merge.update!(state: "running", taken_at: Time.current)
        end
    end
  end

  # Asks to resolve the conflicts of this merge as by, a person, with comment
  # (spec change-merges, "Resolve the conflicts of a merge" and "Conflicts
  # that cannot be resolved"; bug-with-conflicts-resolving design.md,
  # decision 2): a reply request for the change's agent, the comment as by's,
  # and this merge asked for again, waiting for that request, which is
  # returned. Every refusal is reported at once, on the new merge, and
  # creates nothing.
  def resolve!(by:, comment:)
    change.project.with_lock do
      change.reload
      request = ChangeRequest.new(change:, kind: "reply", requested_by: by)
      posted = request.new_comment(comment, by:)
      merge = self.class.new(change:, strategy:, target_branch:, requested_by: by, change_request: request)
      merge.check_askable
      merge.errors.add(:base, :no_conflict) unless conflict? && change.latest_merge == self
      # A taken one is refused as an agent at work.
      merge.errors.add(:base, :open_request) if change.requests.waiting.exists?
      request.errors[:comment].each { |message| merge.errors.add(:comment, message) }
      raise ActiveRecord::RecordInvalid, merge if merge.errors.any?

      # The request first, then its comment, as the thread reads them.
      request.save!
      posted.save!
      merge.tap(&:save!)
    end
  end

  # Validates this new merge and adds an error for everything that keeps its
  # change from being merged now. Called under the project's lock. The latest
  # merge is read once: an open one is always the latest, and one that ends
  # meanwhile is seen either as open or as ended.
  def check_askable
    validate
    if change.archived?
      errors.add(:base, :archived)
    else
      errors.add(:base, :specs_not_archived) unless change.specs_archived?
      errors.add(:base, :agent_at_work) if change.requests.taken.exists?
    end
    latest = change.latest_merge
    errors.add(:base, :open_merge) if latest&.unfinished?
    errors.add(:base, latest.nothing_left, branch: latest.target_branch) if latest&.nothing_left
    if change.workspace.nil?
      errors.add(:base, :no_workspace)
    elsif change.workspace.discarding?
      errors.add(:base, :workspace_discarding)
    elsif change.workspace.runner.revoked?
      errors.add(:base, :runner_revoked)
    end
  end

  def unfinished? = OPEN_STATES.include?(state)

  # Whether it failed because the branches conflict.
  def conflict? = state == "failed" && failure_reason == "conflict"

  # Why nothing is left to merge of the change when this is its latest merge,
  # or nil when another can be asked for (spec change-merges, "Nothing left
  # to merge"): it is in its base branch, also when there was nothing to
  # merge, and no agent has worked on the change since; or the runner's clone
  # no longer has its branch.
  def nothing_left
    return :merged if state == "done" && target_branch == change.base_branch && !worked_on_since?

    :branch_gone if state == "failed" && failure_reason == "branch_missing"
  end

  # Finishes a running merge as its runner reports it (spec change-merges,
  # "Outcome of a merge"): done, with the commit the target branch is at, or
  # nil when there was nothing to merge; or failed, with a reason, and the
  # files and the text that explain it, cut to what is kept.
  def finish!(outcome:, commit: nil, reason: nil, files: [], detail: nil)
    with_lock do
      errors.clear
      errors.add(:base, :not_running) unless state == "running"
      errors.add(:state, :inclusion) unless OUTCOMES.include?(outcome)
      raise ActiveRecord::RecordInvalid, self if errors.any?

      assign_attributes(state: outcome, finished_at: Time.current)
      if outcome == "done"
        self.commit_sha = commit
      else
        assign_attributes(failure_reason: reason, failure_files: files.first(FILES_LIMIT).map { |file| clean(file)[0, FILE_LENGTH] },
          failure_detail: clean(detail.to_s)[0, DETAIL_LENGTH].presence)
      end
      save!
    end
    self
  end

  # Cancels a waiting merge as by (spec change-merges, "Cancel a merge"). A
  # merge that is running or has ended stays as it is. Under the row's lock,
  # which .take! takes too, so that a merge is cancelled or run, never both.
  def cancel!(by:)
    with_lock do
      update!(state: "cancelled", cancelled_by: by, finished_at: Time.current) if state == "waiting"
    end
    self
  end

  # Makes a waiting merge wait for request instead of the one it is linked
  # to. Under the row's lock, as cancelling is.
  def wait_for!(request)
    with_lock do
      update!(change_request: request) if state == "waiting"
    end
  end

  private
    # Whether an agent took a request of the change after a runner took this
    # merge, and so may have added to the branch (spec change-merges, "Work
    # after a merge").
    def worked_on_since?
      change.requests.exists?(taken_at: (taken_at || finished_at)..)
    end

    # Without the null characters a text column cannot hold.
    def clean(text) = text.delete("\u0000")

    def not_into_itself
      errors.add(:target_branch, :own_branch) if target_branch.present? && target_branch == change&.workspace&.branch
    end
end
