import type { ContextReading } from "../api/types.ts"

// The context meter's arithmetic (spec web-client, "Context meter on the
// change page" and "Context meter states"; context-window-tracking
// design.md, decision 7).

// From this share of the window on, the meter warns.
export const WARNING_SHARE = 80

export type ContextLevel = "normal" | "warning" | "full"

// The percent of the window the tokens use, to the nearest whole one, but at
// most 99 while the tokens are below the window, so that the meter never
// says 100% before the context is full; null without a window.
export function contextShare(reading: Pick<ContextReading, "tokens" | "window">): number | null {
  if (!reading.window) return null
  if (reading.tokens >= reading.window) return 100
  return Math.min(99, Math.round((reading.tokens * 100) / reading.window))
}

// Full while the change is blocked, whatever the reading says; warning from
// WARNING_SHARE; normal otherwise, and without a window.
export function contextLevel(reading: Pick<ContextReading, "tokens" | "window">, blocked: boolean): ContextLevel {
  if (blocked) return "full"
  const share = contextShare(reading)
  return share !== null && share >= WARNING_SHARE ? "warning" : "normal"
}
