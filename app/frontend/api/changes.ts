import { api, request, UPLOAD_TIMEOUT_MS } from "./client.ts"
import type {
  AskableKind, Change, ChangeDetail, ChangeFile, ChangeRequest, ChosenPhase, Comment, Effort, Id, Merge, MergeStrategy, OutputPage,
  RequestWithOutput, TaskCard, ToolResult,
} from "./types.ts"

const base = (projectId: Id) => `/projects/${projectId}/changes`
// A change in a path: its id, or an open change's name.
const one = (projectId: Id, ref: Id | string) => `${base(projectId)}/${encodeURIComponent(ref)}`

export interface ChangeFields {
  idea?: string | null
  phase?: ChosenPhase
  // An agent's id to pick, or null for any free agent.
  agent?: Id | null
  // Null for Auto.
  effort?: Effort | null
}

// A merge to ask for: into which branch, and how.
export interface MergeFields {
  target_branch: string
  strategy: MergeStrategy
}

// The idea a moved idea goes just before, or just after.
export type IdeaNeighbour = { before: Id } | { after: Id }

export const changesApi = {
  // Open changes newest first; archived ones most recently archived first.
  list: (projectId: Id, view: "open" | "archived" = "open") => api.get<Change[]>(base(projectId), { view }),
  show: (projectId: Id, ref: Id | string) => api.get<ChangeDetail>(one(projectId, ref)),
  // An empty idea is no idea; no agent is any free agent; no effort is Auto.
  create: (projectId: Id, name: string, idea = "", agent: Id | null = null, effort: Effort | null = null) =>
    api.post<Change>(base(projectId), { name, idea: idea.trim() ? idea : null, agent, effort }),
  // The idea, while the change is in Idea, and the phase.
  update: (projectId: Id, ref: Id | string, fields: ChangeFields) => api.patch<ChangeDetail>(one(projectId, ref), fields),
  archive: (projectId: Id, ref: Id | string) => api.post<Change>(`${one(projectId, ref)}/archival`),
  // Back to only its idea, for good (spec change-reset).
  reset: (projectId: Id, ref: Id | string) => api.post<ChangeDetail>(`${one(projectId, ref)}/reset`),
  // Opens an archived change that still has something to merge (spec changes,
  // "Reopen a change").
  reopen: (projectId: Id, ref: Id | string) => api.post<ChangeDetail>(`${one(projectId, ref)}/reopening`),
  // Moves an open idea just before or just after another open idea, by id
  // (spec changes, "Move an idea in the order").
  place: (projectId: Id, ref: Id | string, neighbour: IdeaNeighbour) => api.put<Change>(`${one(projectId, ref)}/placement`, neighbour),
  // Asks for a step, with the comment field's text, if any, as its comment.
  askStep: (projectId: Id, ref: Id | string, kind: AskableKind, comment = "") =>
    api.post<ChangeRequest>(`${one(projectId, ref)}/requests`, comment.trim() ? { kind, comment } : { kind }),
  cancelRequest: (projectId: Id, requestId: Id) => api.post<ChangeRequest>(`/projects/${projectId}/requests/${requestId}/cancellation`),
  // Restarts a taken request with its change's effort (spec change-effort).
  restartStep: (projectId: Id, requestId: Id) => api.post<ChangeRequest>(`/projects/${projectId}/requests/${requestId}/effort_restart`),
  // Asks to merge the branch of a change whose specs are archived (spec
  // change-merges).
  merge: (projectId: Id, ref: Id | string, fields: MergeFields) => api.post<Merge>(`${one(projectId, ref)}/merges`, fields),
  cancelMerge: (projectId: Id, mergeId: Id) => api.post<Merge>(`/projects/${projectId}/merges/${mergeId}/cancellation`),
  // Asks the change's agent, with comment, to resolve the conflicts of its
  // latest merge, and asks for that merge again after it (spec change-merges).
  resolveMerge: (projectId: Id, mergeId: Id, comment: string) => api.post<Merge>(`/projects/${projectId}/merges/${mergeId}/resolution`, { comment }),
  // The requests that have output, newest first (spec run-logs, "Read output").
  requestsWithOutput: (projectId: Id, ref: Id | string) => api.get<RequestWithOutput[]>(`${one(projectId, ref)}/requests`),
  // A request's output from its start, or the lines after the line with id after.
  output: (projectId: Id, ref: Id | string, requestId: Id, after: Id | null = null) =>
    api.get<OutputPage>(`${one(projectId, ref)}/requests/${requestId}/output`, after === null ? {} : { after: String(after) }),
  // The result of one tool call of a request (spec run-logs, "Read a tool
  // result"); an ApiError with status 404 when the call has none.
  toolResult: (projectId: Id, ref: Id | string, requestId: Id, callId: string) =>
    api.get<ToolResult>(`${one(projectId, ref)}/requests/${requestId}/output/calls/${encodeURIComponent(callId)}`),
  // Cancels the taken request, ends a block, and leaves the change with no agent.
  releaseAgent: (projectId: Id, ref: Id | string) => api.post<ChangeDetail>(`${one(projectId, ref)}/agent_release`),
  // Root, non-archived tasks in column order, done ones included.
  tasks: (projectId: Id, ref: Id | string) => api.get<TaskCard[]>(`${one(projectId, ref)}/tasks`),
  // One OpenSpec file of the last import, such as specs/export/spec.md.
  file: (projectId: Id, ref: Id | string, path: string) => api.get<ChangeFile>(`${one(projectId, ref)}/file`, { path }),
  // The thread, oldest first.
  comments: (projectId: Id, ref: Id | string) => api.get<Comment[]>(`${one(projectId, ref)}/comments`),
  addComment: (projectId: Id, ref: Id | string, body: string, files: File[]) => {
    const form = new FormData()
    form.append("body", body)
    for (const file of files) form.append("attachments[]", file)
    return request<Comment>("POST", `${one(projectId, ref)}/comments`, { body: form, timeout: UPLOAD_TIMEOUT_MS })
  },
}
