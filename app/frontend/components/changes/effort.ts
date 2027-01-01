import { EFFORTS, type Change, type Effort } from "../../api/types.ts"
import { t } from "../../i18n/index.ts"

// The effort of a change (spec web-client, "Effort slider" and "Restart a
// step from the change page"; model-effort design.md, decision 6).

// The slider's positions, from 0; null is Auto.
export const EFFORT_POSITIONS: readonly (Effort | null)[] = [null, ...EFFORTS]

export const effortPosition = (effort: Effort | null): number => EFFORT_POSITIONS.indexOf(effort)

export const effortAt = (position: number): Effort | null => EFFORT_POSITIONS[position] ?? null

// The levels are named as in Claude Code in every language.
export const effortName = (effort: Effort | null): string => effort ?? t("changes.effortAuto")

// A running step whose effort is not the change's: the effort it keeps, the
// one that applies from the next step, and whether a restart is offered,
// which it is not while the change is blocked. Null when there is nothing
// to say.
export interface EffortDifference {
  step: Effort | null
  next: Effort | null
  restartable: boolean
}

export function effortDifference(change: Pick<Change, "archived_at" | "effort" | "request" | "agent">): EffortDifference | null {
  const { request } = change
  if (change.archived_at !== null || request?.state !== "taken" || request.effort === change.effort) return null
  return { step: request.effort, next: change.effort, restartable: !change.agent?.blocked_at }
}
