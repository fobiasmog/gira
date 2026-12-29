## Why

Members can't see how full an agent's context is. Goalner only finds out at the very end, when the `PreCompact` hook reports a full context and blocks the change. Until then there is no warning that the agent is close, and no record of how much context each step used. Claude Code shows this as a bar with "used / window"; the change page should do the same. The data should stay open to other LLM providers later, so each reading keeps its provider, model and effort.

## What Changes

- **Context readings.** The worker reads the size of the run's context from Claude Code's stream-json output after every model turn. The size is the turn's input, cache-creation and cache-read tokens. The worker sends each reading to Goalner with the request's output batches. A reading holds when it was taken, the provider (`anthropic`), the model, the effort (when the run reports one), the tokens in context, and the model's context window (once known). Turns of subagents are left out, since they have contexts of their own.
- **Provider-neutral by design.** Goalner stores readings as plain values and knows nothing about Claude Code. In the worker, a reader built for Claude Code turns its output into readings. A reader for another provider's CLI can be added later without changing what is sent or stored.
- **All readings are kept.** Each request keeps every reading it gets, up to a cap of 5,000, for as long as the request exists.
- **Current context in change responses.** The agent of a change carries its latest reading from the current stint, in the change list and in the change detail. Each finished request in the change history carries its last reading. Both are in the API document, so `showChange` over MCP shows them too.
- **Context meter on the change page.** Next to the request-and-agent line, a meter shows a bar and "277k / 1M · 28%" with the model. Its tooltip gives the provider, model, effort, exact tokens and the time of the reading. The meter turns to a warning colour from 80%, and shows "full" once the change is blocked. Without a known window it shows only the tokens.
- **Compact meter on the changes screen.** The header of an open change shows a small bar and percentage while its agent is on it and a reading exists.
- **Context in the history.** The history line of a finished request ends with the context at the end of that request, e.g. "Fish finished implementing · 412k / 1M (41%)".

Not included:
- the per-category breakdown of Claude Code's `/context` (system prompt, tools, MCP tools, memory, messages). The stream does not carry it, and the thread agreed to go without;
- a mark for the point where Claude Code would compact. Claude Code does not report it;
- a chart or a list endpoint for every reading of a change. They are stored, so either can be added later;
- a context meter on the agents screen;
- an effort setting for agents. The effort is recorded only as the run reports it.

## Capabilities

### New Capabilities

- `context-usage`: readings of an agent's context (provider, model, effort, tokens, window). How runners send them, how they are kept, and how a change's current context and each request's last context appear in change responses.

### Modified Capabilities

- `agent-worker`: the worker reads the run's context after every model turn and sends the readings with the request's output. What it sends besides printed lines now includes readings as well as tool results.
- `web-client`: a context meter on the change page and on the changes screen, and the context at the end of each finished request in the history lines.

## Impact

- Worker: a new Claude Code context reader in `lib/goalner_worker/`, plus changes to `OutputSender` (a readings queue in its batches) and `Worker#watch` (feeding the reader, remembering windows per model).
- Database: a `context_readings` table, one row per model turn, deleted with its request.
- API: the runner output endpoint takes `readings`, and `ChangeAgent` and `ChangeEvent` gain a nullable `context` in `docs/openapi.yaml`. The MCP tools follow from the document, with no new tool.
- Web client: a `ContextMeter` component, the change page's request panel, the changes screen headers, the history lines, and English and Russian texts.
- Rollout: Goalner and workers can be deployed in either order. An older Goalner ignores `readings`, and an older worker sends none.
- Base branch: `main` has moved since this branch was cut. `show-session-id` touched `ChangePage.vue`, `change_serializer.rb`, `types.ts` and `openapi.yaml`, so merge `main` in before implementing.
