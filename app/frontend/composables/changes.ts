import {
  CHANGE_PHASES, type AskableKind, type Change, type ChangeDetail, type ChangeEvent, type ChangePhase, type Column, type Comment, type Id, type MergeStrategy,
  type ProjectAgent, type RequestKind, type TaskCard, type UserCard,
} from "../api/types.ts"

// How far a change has come: its cards in the done column, of all its cards.
export interface ChangeProgress {
  done: number
  total: number
}

const doneColumnIds = (columns: Pick<Column, "id" | "done">[]): Set<Id> =>
  new Set(columns.filter((column) => column.done).map((column) => column.id))

// The cards on a board (spec web-client, "Board change summary").
export function boardProgress(columns: Pick<Column, "id" | "done">[], tasks: Pick<TaskCard, "status_id">[]): ChangeProgress {
  const done = doneColumnIds(columns)
  return { done: tasks.filter((task) => done.has(task.status_id)).length, total: tasks.length }
}

// The root tasks archiving leaves unfinished with the change (spec
// web-client, "Archiving a change").
export function unfinished(progress: ChangeProgress): number {
  return progress.total - progress.done
}

// The task count of a change on the changes screen (spec web-client, "Task
// count of an open change" and "Task count of an archived change"): the plural
// string to show, with the change's tasks as its count and those in a done
// column, or null when no count is shown.
export interface TaskCountText {
  key: "changes.total" | "changes.someDone" | "changes.allDone"
  count: number
  done: number
}

export function taskCountText(
  change: Pick<Change, "phase" | "archived_at" | "task_counts">, columns: Pick<Column, "id" | "done">[],
): TaskCountText | null {
  const { by_status, total: count } = change.task_counts
  const done = [...doneColumnIds(columns)].reduce((sum, id) => sum + (by_status[String(id)] ?? 0), 0)
  const text = (key: TaskCountText["key"]) => ({ key, count, done })

  // An archived change says what was finished, whatever its phase was.
  if (change.archived_at) return count === 0 ? null : text(done === count ? "changes.allDone" : "changes.someDone")
  if (change.phase === "idea" || change.phase === "exploring") return null
  // The reported phase is trusted, so that the text agrees with the group's heading.
  if (change.phase === "done") return text("changes.allDone")
  if (change.phase === "implementing" && count > 0) return text("changes.someDone")
  return text("changes.total")
}

// The order of the phase groups on the changes screen (spec web-client,
// "Changes grouped by phase"): the changes furthest along first, ideas last.
export const PHASE_GROUP_ORDER: readonly ChangePhase[] = ["done", "implementing", "proposed", "exploring", "idea"]

export interface PhaseGroup<T> {
  phase: ChangePhase
  changes: T[]
}

// Open changes grouped by their reported phase, in PHASE_GROUP_ORDER, leaving
// out the phases with no change. The Idea group follows the order of ideas
// that people set, by position (spec changes, "Order of ideas"). In every
// other group, the changes waiting for people come first, then the others,
// each part in the given order: the list's newest first.
export function phaseGroups<T extends Pick<Change, "phase" | "waiting_for_people" | "position">>(changes: readonly T[]): PhaseGroup<T>[] {
  return PHASE_GROUP_ORDER
    .map((phase) => {
      const inPhase = changes.filter((change) => change.phase === phase)
      if (phase === "idea") return { phase, changes: inOrderOfIdeas(inPhase) }
      return { phase, changes: [...inPhase.filter((change) => change.waiting_for_people), ...inPhase.filter((change) => !change.waiting_for_people)] }
    })
    .filter((group) => group.changes.length > 0)
}

// Ideas by position; one with no position yet keeps its place in the given
// order, after those that have one.
export function inOrderOfIdeas<T extends Pick<Change, "position">>(ideas: readonly T[]): T[] {
  return [...ideas].sort((a, b) => (a.position ?? Infinity) - (b.position ?? Infinity))
}

// A change name as it is typed: capitals become lowercase and spaces become
// hyphens (spec web-client, "New change dialog"). One character stays one
// character, so the caret can stay where it was; anything else the server
// refuses with a message.
export function typedChangeName(value: string): string {
  return value
    .replace(/\p{Lu}/gu, (letter) => {
      const lower = letter.toLowerCase()
      return lower.length === letter.length ? lower : letter
    })
    .replace(/\s/g, "-")
}

// One entry of a change's thread: a comment, or a line of its history.
export type ThreadEntry =
  | { kind: "comment"; at: number; comment: Comment }
  | { kind: "event"; at: number; event: ChangeEvent }

// The order a member reads a change's thread in (spec web-client, "Thread
// order").
export type ThreadOrder = "oldest" | "newest"

// Comments and history lines merged by time, oldest first (spec web-client,
// "Change page"). At the same time a history line comes first: a move is
// made before the question asked with it. Newest first is the same list
// reversed, so read from the top the question comes before its move
// (change-spec-thread-order design.md, decision 2).
export function threadEntries(comments: Comment[], history: ChangeEvent[], order: ThreadOrder = "oldest"): ThreadEntry[] {
  const entries: ThreadEntry[] = [
    ...history.map((event) => ({ kind: "event" as const, at: Date.parse(event.created_at), event })),
    ...comments.map((comment) => ({ kind: "comment" as const, at: Date.parse(comment.created_at), comment })),
  ]
  entries.sort((a, b) => a.at - b.at)
  return order === "newest" ? entries.reverse() : entries
}

// Requests and agents (spec web-client, "Requests on the change page";
// add-change-requests design.md, decision 11).

// The step the change page asks for in each reported phase, and its label.
export type StepLabel = "startExploring" | "writeProposal" | "implement" | "continueImplementing" | "archiveAndSync"

const NEXT_STEPS: Record<ChangePhase, { kind: AskableKind; label: StepLabel }> = {
  idea: { kind: "explore", label: "startExploring" },
  exploring: { kind: "propose", label: "writeProposal" },
  proposed: { kind: "implement", label: "implement" },
  implementing: { kind: "implement", label: "continueImplementing" },
  done: { kind: "archive", label: "archiveAndSync" },
}

// None in Done once the specs are archived: what follows is merging, and
// archiving the change, which people do.
export function nextStep(change: Pick<ChangeDetail, "phase" | "specs_archived">): { kind: AskableKind; label: StepLabel } | null {
  return change.phase === "done" && change.specs_archived ? null : NEXT_STEPS[change.phase]
}

// Whether the next step can be asked for: an open change with no open
// request, or with a reply request that nobody has taken, which the step
// replaces.
export function canAskStep(change: Pick<Change, "archived_at" | "request">): boolean {
  if (change.archived_at !== null) return false
  return change.request === null || (change.request.kind === "reply" && change.request.state === "waiting")
}

// Merges (spec web-client, "Merge dialog" to "State of a merge on the change
// page"; merge-to-main-button design.md, decision 9;
// merge-conflict-agent-communications design.md, decisions 3, 4 and 8).

// How a member merges a change: merged or rebased, either of them
// squashed or not.
export const MERGE_CHOICES = ["merge", "rebase"] as const
export type MergeChoice = (typeof MERGE_CHOICES)[number]

// Squashed, either choice puts the change on the target as one commit, which
// is what the strategy squash does (change-final-step-buttons design.md,
// decision 4).
export function mergeStrategy(choice: MergeChoice, squash: boolean): MergeStrategy {
  return squash ? "squash" : choice
}

// Whether a merge of the change has been asked for and has not ended.
export function mergeOpen(change: Pick<Change, "merge">): boolean {
  return change.merge?.state === "waiting" || change.merge?.state === "running"
}

// Whether the change was reset and its runner still has to remove the old
// worktree and branch (spec web-client, "Workspace being discarded on the
// change page").
export function discarding(change: Pick<Change, "workspace">): boolean {
  return change.workspace?.state === "discarding"
}

// Whether a merge can be asked for: of an open change whose specs are
// archived, with no request or merge open and something left to merge, which
// the server says (Change#left_to_merge?).
export function canMerge(change: Pick<ChangeDetail, "archived_at" | "specs_archived" | "left_to_merge" | "request" | "merge">): boolean {
  return change.archived_at === null && change.specs_archived && change.left_to_merge && change.request === null && !mergeOpen(change)
}

// Whether the change's agent can be asked to resolve the conflicts of the
// latest merge: on an open change with no request open.
export function canResolve(change: Pick<Change, "archived_at" | "request" | "merge">): boolean {
  return change.archived_at === null && change.request === null && change.merge?.state === "failed" && change.merge.failure?.reason === "conflict"
}

// Where the latest merge of a change stands, as a message key; none when no
// merge was asked for. One that had nothing to merge is nothing, and one that
// waits until the open reply request has resolved the conflicts is resolving
// (bug-with-conflicts-resolving design.md, decisions 5 and 6).
export type MergeStatus = "waiting" | "resolving" | "running" | "done" | "nothing" | "failed" | "cancelled" | "none"

export function mergeStatus({ merge, request }: Pick<Change, "merge" | "request">): MergeStatus {
  if (!merge) return "none"
  if (merge.state === "waiting" && request?.kind === "reply" && merge.request_id === request.id) return "resolving"
  if (merge.state === "done" && merge.commit === null) return "nothing"
  return merge.state
}

// An agent as the pickers and the page describe it: offline, or online and
// working on a change (named, unless in a project the viewer does not
// share), or free. Working on a change is having a request in progress, the
// list's working_on: an online agent whose changes all wait for people is
// free, since it takes new work (spec web-client, "New change dialog" and
// "Agents screen"; agents-can-switch-between-changes design.md, decision 6).
export type AgentState = { kind: "offline" } | { kind: "free" } | { kind: "busy"; change: string | null }

export function agentState(agent: Pick<ProjectAgent, "online" | "working_on">): AgentState {
  if (!agent.online) return { kind: "offline" }
  return agent.working_on ? { kind: "busy", change: agent.working_on.name } : { kind: "free" }
}

// The line that says where a change's request stands while an agent is on
// the change, as a message key and the values it names. Null while no agent
// is on it: the page then shows the agent menu, "[agent] will take it".
// agents: the project's agents with their states, by id.
// A queued request's elsewhere is the other change the agent is working on:
// its name, "" when it is in a project the viewer does not share, or null
// while the agent works on no other change (spec web-client, "Requests on
// the change page"; agents-can-switch-between-changes design.md, decision 7).
export type StatusLine =
  | { key: "blocked"; agent: UserCard }
  | { key: "working"; agent: UserCard; since: string }
  | { key: "queued"; agent: UserCard; offline: boolean; elsewhere: string | null }
  | { key: "onChange"; agent: UserCard }

export function statusLine(change: Pick<Change, "id" | "request" | "agent">, agents: Map<Id, ProjectAgent>): StatusLine | null {
  const { request, agent } = change
  if (!agent?.on) return null
  if (agent.blocked_at) return { key: "blocked", agent: agent.user }
  if (request?.state === "taken" && request.taken_by && request.taken_at) return { key: "working", agent: request.taken_by, since: request.taken_at }
  if (request?.state === "waiting") {
    const listed = agents.get(agent.user.id)
    const other = listed?.working_on && listed.working_on.id !== change.id ? listed.working_on : null
    return { key: "queued", agent: agent.user, offline: listed?.online === false, elsewhere: other ? (other.name ?? "") : null }
  }
  return { key: "onChange", agent: agent.user }
}

// The agent working on a change now, and the step it does.
export interface WorkAtHand {
  agent: UserCard
  step: RequestKind
}

// Who is working on the change, or null when nobody is (spec web-client,
// "Agent at work on the changes screen"): the agent of its taken request,
// unless the change is blocked or the agent is offline. A request stays
// taken when its worker stops, so being online is what tells work from a
// request left behind (spinner-on-changes-page-for-active-specs design.md,
// decision 1). agents: the project's agents with their states, by id.
export function agentAtWork(change: Pick<Change, "id" | "request" | "agent">, agents: Map<Id, ProjectAgent>): WorkAtHand | null {
  const line = statusLine(change, agents)
  if (line?.key !== "working" || !change.request || !agents.get(line.agent.id)?.online) return null
  return { agent: line.agent, step: change.request.kind }
}

// The steps of a change as its page shows them (spec web-client, "Steps on
// the change page"): its phases, then Archived.
export const PAGE_STEPS = [...CHANGE_PHASES, "archived"] as const
export type PageStep = (typeof PAGE_STEPS)[number]

// A step an agent does that no phase names until it is done (spec
// web-client, "Steps under way on the change page"; more-verbose-working-status
// design.md, decision 1): writing the proposal of a change in Idea or
// Exploring, and archiving a change. A change already in Proposed whose
// proposal is written again is in that step already. work: the agent at
// work on the change, from agentAtWork, so a waiting request, a blocked
// change and an offline agent give none.
export type StepUnderWay = "proposing" | "archiving"

export function stepUnderWay(change: Pick<Change, "phase">, work: WorkAtHand | null): StepUnderWay | null {
  if (work?.step === "propose" && (change.phase === "idea" || change.phase === "exploring")) return "proposing"
  if (work?.step === "archive") return "archiving"
  return null
}

// A step on the change page: passed, current or neither; the step under way
// it reads as, if it is the current one; and whether it carries the spinner.
export type StepMark = "passed" | "current" | "none"

export interface StepView {
  step: PageStep
  mark: StepMark
  underWay: StepUnderWay | null
  working: boolean
}

// The current step is Archived once the change is archived, the step under
// way while there is one, and the change's phase otherwise. A step before
// it is passed if the change reached it, so the steps between the phase and
// a step under way are neither (more-verbose-working-status design.md,
// decision 2). The current step of an open change carries the spinner while
// an agent works on the change.
export function changeSteps(change: Pick<Change, "phase" | "archived_at">, work: WorkAtHand | null): StepView[] {
  const open = change.archived_at === null
  const underWay = open ? stepUnderWay(change, work) : null
  const current: PageStep = !open || underWay === "archiving" ? "archived" : underWay === "proposing" ? "proposed" : change.phase
  const currentIndex = PAGE_STEPS.indexOf(current)
  const phaseIndex = PAGE_STEPS.indexOf(change.phase)
  return PAGE_STEPS.map((step, index) => {
    const isCurrent = index === currentIndex
    return {
      step,
      mark: isCurrent ? "current" : index < currentIndex && index <= phaseIndex ? "passed" : "none",
      underWay: isCurrent ? underWay : null,
      working: isCurrent && open && work !== null,
    }
  })
}

// Whether the agent's worker is running its session now (spec web-client,
// "Note on a running session"; show-session-id design.md, decision 4): the
// change's request is taken, which only the agent on the change does, and
// the agent has a session.
export function sessionRunning(change: Pick<Change, "request" | "agent">): boolean {
  return change.request?.state === "taken" && !!change.agent?.session_id
}

// Whether a person's comment would ask for a reply: on an open change past
// Idea with no open request (spec change-requests, "Reply requests").
export function asksForReply(change: Pick<Change, "archived_at" | "phase" | "request">): boolean {
  return change.archived_at === null && change.phase !== "idea" && change.request === null
}

// While a change has an open request, its page reloads it this often.
export const REFRESH_MS = 10_000

// Calls refresh every interval while it is set running and the page is
// visible; set(false) stops it.
export function refresher(refresh: () => unknown, interval = REFRESH_MS, visible = () => document.visibilityState === "visible") {
  let timer: ReturnType<typeof setInterval> | null = null
  return {
    set(running: boolean) {
      if (running && timer === null) {
        timer = setInterval(() => { if (visible()) void refresh() }, interval)
      } else if (!running && timer !== null) {
        clearInterval(timer)
        timer = null
      }
    },
    get running() {
      return timer !== null
    },
  }
}
