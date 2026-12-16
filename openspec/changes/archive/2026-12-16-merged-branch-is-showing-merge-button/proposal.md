# Proposal

## Why

The page of an archived change offers "Merge" whenever no merge is waiting or running. A merge that is done counts the same as one that failed, so a change that says "Merged into main as 3660ea3" still has a "Merge" button next to it. The button can do harm: after a squash merge was reverted on `main`, merging again brought the reverted work back and reported success.

The worker already finds out when there is nothing to merge, or when the branch is gone, and reports it. The page shows that text and keeps the button.

## What Changes

- **The button goes away when nothing is left to merge.** On an archived change, "Merge" and its arrow are no longer offered once the latest merge
  - is done and went into the change's base branch, whether it added commits or found nothing to merge; or
  - failed because the clone no longer has the change's branch, whatever the target was.
- **The button stays to try again** after a conflict, any other failure or a cancelled merge, and after a merge into another branch than the base branch.
- **Goalner refuses such a merge too,** and says why, so that a page left open in another tab cannot start one.
- **The worker checks the whole branch before it merges.** When the branch would change nothing in the target, the worker adds no commit, whatever the way to merge. Today there are two gaps:
  - "Rebase and merge" of a branch that was already squashed by hand can fail with a conflict;
  - commits that cancel each other out are still added, by a rebase, and by a merge when the target has not moved on.
- **A conflict still leaves nothing behind:** no commit, no changed file, no unfinished merge or rebase. This is how the worker works today, and the new check keeps it so.

Not included:
- Finding out that a branch was merged by hand or through a pull request before someone chooses "Merge". Such a change shows the button until then; the worker finds nothing to merge, and the button goes away.
- Recognising a branch that was squashed by hand when the target has changed the same lines since. Git reports a conflict, as for any other, and the button stays.
- Bringing the button back when someone undoes a merge in git, or restores a deleted branch. They merge by hand.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-merges`: a new requirement "Nothing left to merge" says when a change takes no more merges; "Ask for a merge" no longer promises another merge after every merge that ended.
- `agent-worker`: a new requirement "Check before merging": a branch that would change nothing in the target is not merged, by any strategy.
- `web-client`: "Merge an archived change" offers the button only while something is left to merge.

## Impact

- Server: `app/models/change_merge.rb`, and the error texts in `config/locales/en.yml` and `ru.yml`. No migration.
- Worker: `lib/goalner_worker/merge.rb`. Workers use it after a restart.
- Web client: `app/frontend/composables/changes.ts`. No new texts.
- API: no documented operation or response changes, since the API has no operation that asks for a merge.
- Docs: "Merge a change" in `README.md`.
- Tests: several existing ones ask for a second merge into `main` after one that is done, which is now refused. They are adapted.
