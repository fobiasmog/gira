# Tasks

## 1. Session in change responses <!-- goalner:TEST-227 -->

- [x] 1.1 In `app/serializers/change_serializer.rb`, add `session_id: @change.agent_session_id` to `#agent`, and say so in the class and method comments (design decision 1). Add `session_id` to `ChangeAgent` in `docs/openapi.yaml`: required, a `uuid` string or `null`, described as the Claude Code session of the agent's stint, `null` while it is only picked or has no session yet, and ended by a release or an archive. Add it to any example that shows a change's agent. Verify with tests in `test/controllers/api/projects/changes_controller_test.rb` for each scenario of `agent-workspaces` "Session in change responses": an agent on the change names its session, in the list and when opened, also for an API token; a picked agent gives `null`; after a release no session is named. Verify that the file and `bin/openapi-verify` pass. <!-- goalner:TEST-228 -->

## 2. Session on the change page <!-- goalner:TEST-229 -->

- [x] 2.1 Add `session_id: string | null` to `ChangeAgent` in `app/frontend/api/types.ts`. Add a pure `sessionRunning(change)` to `app/frontend/composables/changes.ts` that is true while the change's request is taken and its agent has a session (design decision 4). Verify with cases in `app/frontend/composables/changes.test.ts`: taken with a session, waiting, no request, and taken without a session. Verify that `pnpm test` and `pnpm typecheck` pass. <!-- goalner:TEST-230 -->
- [x] 2.2 In `app/frontend/components/changes/ChangeWorkspace.vue`, add the optional props `session` and `runningBy`. When `session` is set, draw a row after the facts line and before the path: "Session id", `claude --resume <session>` in a `<code>`, and a "Copy command" button that copies that command. When the clipboard is refused, the button selects the code's text and toasts `common.copyFailed`. While `runningBy` is set, the row ends with the muted note "{name}'s worker is running this session: resuming it now would split the conversation." (design decisions 2, 3 and 5). Add the texts to `app/frontend/i18n/en.ts` and `ru.ts`. In `ChangePage.vue`, pass `change.agent?.session_id` and, when `sessionRunning(change)` is true, the agent's name. Verify with tests in `test/system/change_page_test.rb` for every scenario of `web-client` "Session on the change page" and "Note on a running session". Copying should put `claude --resume <id>` on the clipboard, as the path test checks with `window.__copied`. Verify that the file, `pnpm policy` and `app/frontend/i18n/i18n.test.ts` pass. <!-- goalner:TEST-231 -->
- [x] 2.3 In `README.md`, at step 3 of the worker's run, say that the change page shows `claude --resume <session id>` in the workspace panel, below the branch, with a copy control. Explain that running it in the workspace continues the conversation once no request is taken, and that a release or an archive ends the session. Verify by reading the paragraph against the specs. <!-- goalner:TEST-232 -->

## 3. Whole suite <!-- goalner:TEST-233 -->

- [x] 3.1 Run the whole suite: `bin/rails test`, `bin/rails test:system`, `bin/openapi-verify`, `pnpm typecheck`, `pnpm policy`, `pnpm test` and `bin/rubocop`. Verify that all pass. <!-- goalner:TEST-234 -->

## Workflow follow-up

- Archive the change after review.
