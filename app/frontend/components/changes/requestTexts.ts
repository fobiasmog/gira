import type { Change, ChangeEvent, Merge, ProjectAgent } from "../../api/types.ts"
import { agentState, mergeStatus, type StatusLine, type WorkAtHand } from "../../composables/changes.ts"
import { language, t } from "../../i18n/index.ts"
import { formatDateTime } from "../../i18n/format.ts"
import { personName } from "../../i18n/people.ts"
import { contextHistory } from "./contextTexts.ts"

// The texts of requests, agents and merges (spec web-client, "Requests on the
// change page", "New change dialog", "Agent at work on the changes screen"
// and "State of a merge on the change page"), in the viewer's language.

// An agent as the pickers offer it: free, working on which change, or offline.
export function agentOption(agent: Pick<ProjectAgent, "name" | "online" | "working_on">): string {
  const state = agentState(agent)
  const name = agent.name
  if (state.kind === "offline") return t("changes.agentOffline", { name })
  if (state.kind === "free") return t("changes.agentFree", { name })
  return state.change ? t("changes.agentBusy", { name, change: state.change }) : t("changes.agentBusyElsewhere", { name })
}

// The status line of a change's request while an agent is on the change.
export function statusText(line: StatusLine): string {
  const name = line.agent.name
  switch (line.key) {
    case "blocked": return t("changePage.blocked", { name })
    case "working": return t("changePage.working", { name, time: formatDateTime(language.value, line.since) })
    case "onChange": return t("changePage.onChange", { name })
    case "queued": return queuedText(name, line)
  }
}

// Queued for an offline agent, which works on nothing; for one working on
// another change, named or in a project the viewer does not share; or for
// one working on nothing else (agents-can-switch-between-changes design.md,
// decision 7).
function queuedText(name: string, { offline, elsewhere }: { offline: boolean; elsewhere: string | null }): string {
  if (offline) return t("changePage.queuedOffline", { name })
  if (elsewhere === null) return t("changePage.queued", { name })
  return elsewhere ? t("changePage.queuedWorking", { name, change: elsewhere }) : t("changePage.queuedBusy", { name })
}

// Who is working on a change and on which step, as its spinner says it.
export function workingText({ agent, step }: WorkAtHand): string {
  return t("changes.working", { name: agent.name, step: t(`changePage.requestSteps.${step}`) })
}

// What the texts of a change's latest merge name.
function mergeFacts({ merge, workspace }: Pick<Change, "merge" | "workspace">) {
  return {
    target: merge?.target_branch ?? "", commit: merge?.commit?.slice(0, 7) ?? "", branch: workspace?.branch ?? "", runner: workspace?.runner.name ?? "",
  }
}

// Where the latest merge of a change stands.
export function mergeText(change: Pick<Change, "merge" | "request" | "workspace">): string {
  return t(`changePage.mergeStates.${mergeStatus(change)}`, mergeFacts(change))
}

// Why it failed, and what to do about it.
export function mergeFailureText(change: Pick<Change, "merge" | "workspace">): string {
  const failure = change.merge?.failure
  return failure ? t(`changePage.mergeFailures.${failure.reason}`, mergeFacts(change)) : ""
}

// Conflicting files named in the comment below, which has a length limit.
const FILES_NAMED = 30

// The comment that asks the change's agent to resolve the conflicts of merge
// (spec web-client, "Resolve conflicts from the change page"), as Markdown.
export function resolveComment({ target_branch, strategy, failure }: Merge): string {
  const files = failure?.files ?? []
  const listed = files.slice(0, FILES_NAMED).map((file) => `- \`${file.slice(0, 200)}\``)
  if (files.length > FILES_NAMED) listed.push(`- ${t("changePage.resolveMore", { count: files.length - FILES_NAMED })}`)
  const asked = t("changePage.resolveComment", { target: target_branch, way: t(`changePage.resolveWays.${strategy}`) })
  return listed.length ? `${asked}\n\n${t("changePage.mergeFiles")}:\n\n${listed.join("\n")}` : asked
}

function mergeLine(event: ChangeEvent, name: string): string {
  const facts = { name, target: event.merge!.target_branch, commit: event.merge!.commit?.slice(0, 7) ?? "" }
  switch (event.state) {
    case "done": return t(event.merge!.commit ? "changePage.mergeDoneLine" : "changePage.mergeNothingLine", facts)
    case "failed": return t("changePage.mergeFailedLine", facts)
    case "cancelled": return t("changePage.mergeCancelledLine", facts)
    default: return t("changePage.mergeAskedLine", facts)
  }
}

// A line of the change's history in the thread.
export function historyText(event: ChangeEvent): string {
  const name = personName(event.actor)
  switch (event.kind) {
    case "phase": return t("changePage.movedLine", { name, phase: t(`changes.phases.${event.phase!}`) })
    case "import": return t("changePage.importedLine", { name, files: (event.paths ?? []).join(", ") })
    case "release": return t("changePage.releaseLine", { name, agent: event.agent ? personName(event.agent) : "" })
    case "block": return t("changePage.blockLine", { name })
    case "restart": return t("changePage.restartLine", { name })
    case "reopen": return t("changePage.reopenLine", { name })
    case "merge": return mergeLine(event, name)
    case "request": {
      const step = t(`changePage.requestSteps.${event.step!}`)
      const line = t(`changePage.${event.state!}Line`, { name, step })
      // A finished request ends with its context at the end (spec
      // web-client, "Context in the history lines").
      return event.context ? t("changePage.contextLine", { line, context: contextHistory(event.context) }) : line
    }
  }
}
