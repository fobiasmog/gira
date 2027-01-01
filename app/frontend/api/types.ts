// JSON shapes returned by the API, mirroring app/serializers and the inline
// JSON of app/controllers/api. Timestamps are ISO 8601 strings.

export type Id = number
export type Timestamp = string
export type Language = "en" | "ru"

export const CONTACT_SERVICES = ["fb", "vk", "tg", "ig", "slack"] as const
export type ContactService = (typeof CONTACT_SERVICES)[number]
export type ContactLinks = Partial<Record<ContactService, string>>

// agent: an agent's account rather than a person's. deleted: true only for a
// deleted agent, which still appears on its past work.
export interface UserCard {
  id: Id
  name: string
  email_address: string
  avatar_url: string | null
  agent: boolean
  deleted: boolean
}

export interface Profile extends UserCard {
  lang: Language
  contact_links: ContactLinks
  admin: boolean
  // Whether they squash a change into one commit when merging it.
  squash_merges: boolean
}

export interface Project {
  id: Id
  title: string
  short_name: string
  owner_id: Id
  owned_by_me: boolean
  // Its open changes whose agent runs on a runner without a clone of it
  // (spec projects, "Changes missing a clone"); 0 when there are none.
  changes_missing_clone: number
}

export interface Column {
  id: Id
  title: string
  color: string | null
  position: number
  done: boolean
}

export interface Label {
  id: Id
  title: string
}

export interface TaskCard {
  id: Id
  number: number
  key: string
  title: string
  status_id: Id
  position: number | null
  parent_id: Id | null
  // The change the task belongs to (spec changes); a subtask's is its card's.
  change_id: Id | null
  change: ChangeReference | null
  // Whether the task's mark is in its change's tasks.md: imports update it,
  // and it stays in its change.
  in_tasks_md: boolean
  label_id: Id | null
  assignee_id: Id | null
  deadline: Timestamp | null
  important: boolean
  completed_at: Timestamp | null
  archived_at: Timestamp | null
  subtask_count: number
  subtask_done_count: number
  comment_count: number
}

export interface Subtask {
  id: Id
  number: number
  key: string
  title: string
  complete: boolean
}

export interface TaskDetail extends TaskCard {
  description: string | null
  created_at: Timestamp
  creator: UserCard | null
  assignee: UserCard | null
  status: Pick<Column, "id" | "title" | "done">
  label: Label | null
  subtasks: Subtask[]
}

export interface Attachment {
  filename: string
  byte_size: number
  content_type: string
  url: string
  preview_url: string | null
}

export interface Comment {
  id: Id
  body: string
  author: UserCard
  created_at: Timestamp
  updated_at: Timestamp
  attachments: Attachment[]
}

export interface Invitation {
  id: Id
  email: string
  expires_at: Timestamp
  inviter_id: Id
}

export interface ChangeReference {
  id: Id
  name: string
}

// Root, non-archived tasks; by_status keys are column ids.
export interface TaskCounts {
  by_status: Record<string, number>
  total: number
}

// A change (spec changes): open while archived_at is null.
// The phases of a change, in order. Done is reported, never chosen.
export const CHANGE_PHASES = ["idea", "exploring", "proposed", "implementing", "done"] as const
export type ChangePhase = (typeof CHANGE_PHASES)[number]
export type ChosenPhase = Exclude<ChangePhase, "done">

// How much effort agents spend, lowest first, as Claude Code names the
// levels (spec change-effort); null stands for Auto.
export const EFFORTS = ["low", "medium", "high", "xhigh", "max"] as const
export type Effort = (typeof EFFORTS)[number]

export interface Change extends ChangeReference {
  archived_at: Timestamp | null
  phase: ChangePhase
  // Its place in the order of the project's ideas, from 0 (spec changes,
  // "Order of ideas"); null for a change that is not an open idea.
  position: number | null
  // The effort its steps get when an agent takes them; null for Auto.
  effort: Effort | null
  // Its agent's context is full, or it has no open request and the newest
  // comment of its thread was written by an agent.
  waiting_for_people: boolean
  task_counts: TaskCounts
  // The open request, waiting or taken.
  request: ChangeRequest | null
  // Picked, or on the change; null for any free agent.
  agent: ChangeAgent | null
  // The branch its work starts from: main for every change for now.
  base_branch: string
  // Its working copy on a runner's machine; null until a runner records one.
  workspace: Workspace | null
  // The latest merge of its branch; null when none was asked for.
  merge: Merge | null
}

// The workspace of a change (spec agent-workspaces): a git worktree on one
// runner's machine. Active while the change is open; once it is archived,
// removed, or kept because it holds uncommitted changes. Discarding after a
// reset, until its runner has removed the worktree and the branch.
export type WorkspaceState = "active" | "kept" | "removed" | "discarding"

export interface Workspace {
  id: Id
  runner: { name: string }
  path: string
  branch: string
  base_branch: string
  state: WorkspaceState
  recorded_at: Timestamp
  // The latest checkpoint its runner reported.
  checkpoint: { head_commit: string; uncommitted: boolean; at: Timestamp } | null
}

// A merge of a change's branch into another branch (spec change-merges),
// done by a worker on the machine of its workspace's runner.
export type MergeStrategy = "squash" | "merge" | "rebase"
export type MergeState = "waiting" | "running" | "done" | "failed" | "cancelled"
export type MergeFailureReason = "conflict" | "target_missing" | "branch_missing" | "uncommitted" | "target_in_use" | "error"

export interface Merge {
  id: Id
  target_branch: string
  strategy: MergeStrategy
  state: MergeState
  requested_by: UserCard
  // The request it waits for or waited for: the reply request in which the
  // agent resolves the conflicts of the merge before it.
  request_id: Id | null
  created_at: Timestamp
  finished_at: Timestamp | null
  // What a merge that is done brought the target branch to; null when there
  // was nothing to merge.
  commit: string | null
  failure: { reason: MergeFailureReason; files: string[]; detail: string | null } | null
}

// Requests for the steps of a change (spec change-requests). People ask for
// all kinds but reply, which comments create.
export const REQUEST_KINDS = ["explore", "propose", "implement", "archive", "reply"] as const
export type RequestKind = (typeof REQUEST_KINDS)[number]
export type AskableKind = Exclude<RequestKind, "reply">
export type RequestState = "waiting" | "taken" | "done" | "failed" | "cancelled"

export interface ChangeRequest {
  id: Id
  kind: RequestKind
  state: RequestState
  // The explore request a person's edit of the idea in Exploring asked for.
  restart: boolean
  // The effort its step runs with; null for Auto, and while it waits.
  effort: Effort | null
  change: ChangeReference & { phase: ChangePhase }
  requested_by: UserCard
  taken_by: UserCard | null
  // The agent that finished it, or who cancelled it.
  finished_by: UserCard | null
  created_at: Timestamp
  taken_at: Timestamp | null
  finished_at: Timestamp | null
}

// A request of a change with the output its worker sent (spec run-logs,
// "Read output"): how many lines, whether lines were dropped at the cap,
// when the last one arrived, whether tool results were dropped at theirs,
// and the ids of its tool calls that failed, in the order their results
// arrived.
export interface RequestWithOutput extends ChangeRequest {
  output: { lines_count: number; cut: boolean; last_at: Timestamp; results_cut: boolean; failed_calls: string[] }
}

// A line of a request's output, as the worker printed it, with the id of
// the tool call it shows, if any. Ids grow in the order Goalner received
// the lines.
export interface OutputLine {
  id: Id
  text: string
  call_id: string | null
}

// The result of a tool call (spec run-logs, "Read a tool result"): its
// text as the agent got it, whether the call failed, and whether the text
// was cut at 100,000 characters.
export interface ToolResult {
  text: string
  error: boolean
  cut: boolean
}

// Lines of a request's output after a given one: at most 1,000, with more
// when others follow.
export interface OutputPage {
  lines: OutputLine[]
  more: boolean
  cut: boolean
}

// The agent of a change: on it once it took the change's first request,
// picked before. blocked_at: since when its context is full. session_id: the
// Claude Code session of its stint on the change, null while it is only
// picked or has none yet (spec agent-workspaces, "Session in change
// responses"). missing_clone: the runner it runs on, when that runner has no
// clone of the change's project, so the change can never get a step (spec
// change-requests, "Agent without a clone"); null otherwise.
export interface ChangeAgent {
  user: UserCard
  on: boolean
  since: Timestamp | null
  blocked_at: Timestamp | null
  session_id: string | null
  missing_clone: { runner: string } | null
  // The agent's current context: its latest reading since it was put on the
  // change, or null (spec context-usage, "Current context of a change").
  context: ContextReading | null
}

// How full an agent's context was after one model turn (spec context-usage,
// "Context readings"), alike for every provider. window: the model's context
// window in tokens; null while the worker does not know it yet.
export interface ContextReading {
  provider: string
  model: string
  effort: string | null
  tokens: number
  window: number | null
  read_at: Timestamp
}

// One line of a change's history: a phase move, an import with the files it
// brought, tasks.md included, a step of a request, the release of the
// change's agent, a block because the agent's context is full, a person's
// restart of exploring by editing the idea, or a person's reopening of the
// archived change.
export interface ChangeEvent {
  kind: "phase" | "import" | "request" | "release" | "block" | "restart" | "reopen" | "merge"
  // For a merge that is done or failed, who asked for it.
  actor: UserCard
  phase: ChosenPhase | null
  paths: string[] | null
  // The released agent.
  agent: UserCard | null
  step: RequestKind | null
  state: "asked" | "taken" | "done" | "failed" | "cancelled" | null
  merge: { target_branch: string; strategy: MergeStrategy; commit: string | null; reason: MergeFailureReason | null } | null
  // For a request that is done or failed, its last context reading.
  context: ContextReading | null
  created_at: Timestamp
}

// A file of a change's last import, as opening the change lists it.
export interface ChangeFileEntry {
  path: string
  length: number
}

export interface ChangeFile {
  path: string
  text: string
}

// An opened change, with its idea, history, files and last OpenSpec import
// (null until the first).
export interface ChangeDetail extends Change {
  idea: string | null
  // Whether an agent has archived the OpenSpec change and synced its specs.
  specs_archived: boolean
  // Whether its branch may hold work that is not merged.
  left_to_merge: boolean
  imported_by: UserCard | null
  imported_at: Timestamp | null
  tasks_text: string | null
  history: ChangeEvent[]
  files: ChangeFileEntry[]
  cards: TaskCard[]
}

// The board of one open change, or of the tasks in no change (change: null),
// with the project's open changes, newest first.
export interface Board {
  project: Project
  columns: Column[]
  tasks: TaskCard[]
  members: UserCard[]
  labels: Label[]
  change: ChangeReference | null
  changes: Change[]
}

export type ApiTokenAccess = "read" | "read_write"

// A personal API token. The value itself is never listed: only its last four
// characters.
export interface ApiToken {
  id: Id
  name: string
  access: ApiTokenAccess
  last_characters: string
  expires_at: Timestamp
  created_at: Timestamp
  last_used_at: Timestamp | null
}

// The creation response, the only one that carries the value.
export interface NewApiToken extends ApiToken {
  token: string
}

// An MCP connection: one client, such as claude.ai, reaching all of the
// user's projects with the access chosen at consent.
export interface Connection {
  id: Id
  client_name: string
  redirect_host: string | null
  access: ApiTokenAccess
  connected_at: Timestamp
  last_active_at: Timestamp
}

// Where an agent token works.
export type AgentChannel = "api" | "mcp"

// An agent, for the people who handle it. Its id is its account's id: the
// one member lists, assignees and comment authors carry.
export interface Agent extends UserCard {
  created_by: UserCard
  created_at: Timestamp
  deleted_at: Timestamp | null
  // Its settings, which its worker passes to every run; null when unset.
  model: string | null
  instructions: string | null
}

// What an agent's settings are edited with; a null clears one.
export interface AgentSettings {
  name?: string
  model?: string | null
  instructions?: string | null
}

// Where an agent runs: its live lease of a runner, and since when.
export interface AgentLease {
  runner: { name: string }
  owner: UserCard
  since: Timestamp
}

// An agent in a project's list. removable: it belongs to another project
// too, so it can be removed from this one.
// checked_in_at: its last take of a request in the project; online while it
// is younger than the server's online window (15 seconds unless configured)
// and its runner has not released it since (agent-online-pinging-timings
// design.md, decision 2).
// working_on: the change of its request in progress, in any project, unnamed
// when it is in a project the viewer does not share; null while it works on
// nothing. changes: the open changes of this project it is on, by name
// (agents-can-switch-between-changes design.md, decision 6).
export interface ProjectAgent extends Agent {
  token_count: number
  removable: boolean
  checked_in_at: Timestamp | null
  online: boolean
  working_on: { id: Id | null; name: string | null; project_id: Id | null } | null
  changes: { id: Id; name: string }[]
  // null while it runs nowhere.
  lease: AgentLease | null
}

// An agent the user can see, with the projects they share.
export interface VisibleAgent extends Agent {
  projects: Pick<Project, "id" | "title" | "short_name">[]
}

// An agent's token. The value itself is never listed: only its last four
// characters.
export interface AgentToken {
  id: Id
  name: string
  issuer: UserCard
  access: ApiTokenAccess
  channels: AgentChannel[]
  last_characters: string
  created_at: Timestamp
  last_used_at: Timestamp | null
}

// The response that issues a token, the only one that carries the value.
export interface NewAgentToken extends AgentToken {
  token: string
  // The MCP endpoint, as the server knows it.
  mcp_url: string
}

// A runner (spec agent-runners): a machine's credential, which leases agents
// to run them. Its secret is never listed: only its last four characters.
export interface Runner {
  id: Id
  name: string
  last_characters: string
  created_at: Timestamp
  last_contact_at: Timestamp | null
  // The agents it runs now.
  agents: { id: Id; name: string; since: Timestamp }[]
}

// The response that creates a runner or rotates its secret, the only one
// that carries the secret, with the address to register it for.
export interface NewRunner extends Runner {
  secret: string
  goalner_url: string
}

export interface Announcement {
  id: Id
  body: string
  created_at: Timestamp
}

export interface StatisticsTask {
  id: Id
  key: string
  title: string
  important: boolean
}

export interface StatisticsProject {
  project: Pick<Project, "id" | "title" | "short_name">
  columns: { id: Id; title: string; tasks: StatisticsTask[] }[]
}

export interface Deadline extends StatisticsTask {
  deadline: Timestamp
  project_id: Id
}

export type FieldErrors = Record<string, string[]>

export interface ErrorEnvelope {
  error: { code: string; message: string; fields?: FieldErrors }
}
