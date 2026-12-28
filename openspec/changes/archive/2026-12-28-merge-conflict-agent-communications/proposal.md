# Proposal

## Why

When an agent finishes "Archive and sync specs", Goalner archives the change: the agent is released, its worktree is removed and the thread closes. Only then can the branch be merged. If that merge ends in a conflict, nobody is left to ask, and a person has to fix the branch by hand. A change should stay open, with its agent, until a person says it is finished.

## What Changes

The last steps of a change become: Done → specs archived and synced → merged → conflicts resolved, if any → archived by a person.

- **BREAKING: Only people archive a change.** When the agent finishes "Archive and sync specs", the change stays open in Done, with its agent, workspace and conversation, and shows that its specs are archived. An agent that calls `archiveChange` is refused.
- **Merging comes before archiving.** "Merge" is offered on the open change once its specs are archived, and not while a request is open. Archived changes no longer offer it.
- **"Resolve conflicts"** is offered when the latest merge failed with a conflict. It posts a ready-made comment that asks the change's agent to fix the branch. The thread works as usual, so people can also write their own comment.
- **The agent resolves conflicts on the change's branch only.** It merges the target into the branch, or rebases the branch when the merge was "Rebase and merge". It never merges into the target: a person presses "Merge" again.
- **"Merge" comes back when an agent has worked on the change since its last merge**, so that later work can be merged too.
- **"Archive only" keeps its name and is the final step.** Its dialog leaves out the sentence about unsynced specs once they are synced, and says when the branch is not merged. Merging is not required. Afterwards the browser goes to the Changes page, and a worker removes the worktree within seconds instead of at its next start.
- **"Reopen"** is offered on an archived change that still has something to merge, such as one archived before this update whose merge failed. It brings the change back with its branch, so that it can be merged and its conflicts resolved.

Not included:
- Merging again by itself once the conflicts are resolved.
- A new phase. The change stays in Done.
- Resuming the agent's earlier conversation after "Reopen". An agent starts a new one and reads the thread.
- Asking an agent about merges that failed for other reasons with a button. People can write in the thread.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-merges`: merges are asked for on open changes whose specs are archived, and wait for the agent; when something is left to merge.
- `change-requests`: finishing an archive request no longer archives the change.
- `changes`: only people archive; whether the specs are archived; reopening a change, and its line in the history.
- `agent-workspaces`: a workspace becomes active again when its change is reopened.
- `agent-worker`: workspaces are removed in every waiting round and never while in use; merges of open changes; how the instructions tell the agent to resolve conflicts.
- `agent-runners`: the reason a runner needs no lease to merge.
- `web-client`: the order of the last steps on the change page, "Resolve conflicts", "Reopen", the archive dialog, and going to the Changes page after archiving.

## Impact

- Server: `ChangeRequest`, `ChangeMerge`, `Change`, `Workspace`, `ChangeEvent`, the archivals controller, a new reopenings controller, the change serializer, and texts in `config/locales`. One migration, for the new kind of history line.
- Worker: `lib/goalner_worker/worker.rb`, `local_state.rb` and `instructions.md`. Workers have to be restarted to pick this up.
- Web client: `ChangePage.vue`, `ChangeMerge.vue`, `ArchiveChangeDialog.vue`, `composables/changes.ts`, `api/changes.ts` and the texts.
- API: opening a change also returns `specs_archived` and `left_to_merge`; `archiveChange` answers agents with 403; the history has the kind `reopen`.
- Docs: `README.md` and `docs/openapi.yaml`.
