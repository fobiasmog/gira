import type { ContextReading } from "../../api/types.ts"
import { contextShare } from "../../composables/context.ts"
import { language, t } from "../../i18n/index.ts"
import { formatNumber, formatTimeAgo, formatTokens } from "../../i18n/format.ts"

// The texts of the context meter and of the history lines (spec web-client,
// "Context meter on the change page", "Details of the context meter",
// "Context on the changes screen" and "Context in the history lines"), in
// the viewer's language.

const short = (value: number) => formatTokens(language.value, value)

// "277k / 1M · 28%", "900k / 1M · full" while blocked, or "41k tokens"
// without a window.
export function contextUsage(reading: ContextReading, blocked: boolean): string {
  const share = contextShare(reading)
  if (share === null) return t("changePage.context.tokens", { tokens: short(reading.tokens) })
  const facts = { tokens: short(reading.tokens), window: short(reading.window!), share }
  return t(blocked ? "changePage.context.usageFull" : "changePage.context.usage", facts)
}

// "28%", "full" while blocked, or "41k tokens" without a window.
export function contextCompact(reading: ContextReading, blocked: boolean): string {
  if (blocked) return t("changePage.context.full")
  const share = contextShare(reading)
  return share === null ? t("changePage.context.tokens", { tokens: short(reading.tokens) }) : t("changePage.context.share", { share })
}

// "anthropic · claude-opus-5-5 · effort: not reported · 277,113 of 1,000,000
// tokens · 2 minutes ago": the meter's tooltip and accessible name.
export function contextDetails(reading: ContextReading, now = new Date()): string {
  const facts = {
    provider: reading.provider,
    model: reading.model,
    effort: reading.effort ? t("changePage.context.effort", { effort: reading.effort }) : t("changePage.context.noEffort"),
    tokens: formatNumber(language.value, reading.tokens),
    window: reading.window ? formatNumber(language.value, reading.window) : "",
    time: formatTimeAgo(language.value, reading.read_at, now),
  }
  return t(reading.window ? "changePage.context.details" : "changePage.context.detailsNoWindow", facts)
}

// "96k / 1M (10%)", or "41k tokens" without a window: the end of a finished
// request's history line.
export function contextHistory(reading: ContextReading): string {
  const share = contextShare(reading)
  if (share === null) return t("changePage.context.tokens", { tokens: short(reading.tokens) })
  return t("changePage.context.history", { tokens: short(reading.tokens), window: short(reading.window!), share })
}
