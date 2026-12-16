# Design

## Context

See proposal.md for why. What this design builds on:

- **The page decides from the latest merge.** `canMerge` in `composables/changes.ts` offers the button on an archived change that has a workspace and no open merge. A change's response has its base branch and its latest merge, with target, state, commit and failure reason, so the page already knows all it needs.
- **The server asks under the project's lock.** `ChangeMerge.ask!` refuses an open merge, a missing workspace and a revoked runner. A merge is finished under the lock of its own row, not the project's, so one can end while another is being asked for.
- **The worker merges without a working copy.** `GoalnerWorker::Merge#prepare` works out the new commit with `git merge-tree` and `git commit-tree`, which write only unreferenced objects. Only then does `#move` move the target branch, as a whole or not at all (merge-to-main-button design.md, decision 5).
- **The check for nothing to merge differs by strategy.** Every strategy stops when the branch is an ancestor of the target. Then `squash` compares the merged tree with the target's. `merge` does too, but only after it has tried to fast-forward. `rebase` compares commit by commit, and never looks at the whole.

## Goals / Non-Goals

**Goals:**
- The page and the server agree on when nothing is left to merge.
- One check for an empty result, in one place, for all strategies.

**Non-Goals:**
- Asking the runner about a branch before someone chooses "Merge".
- Storing on the change that it was merged.

## Decisions

### 1. The rule looks at the latest merge, and nothing is stored

Nothing is left to merge when the latest merge is `done` and its target is the change's base branch, or when it is `failed` with `branch_missing`. `ChangeMerge` gets this as a method, and `changes.ts` as a function beside `mergeOpen`, which `canMerge` then uses.

The latest merge is enough: once the rule holds, no other merge can follow. Only a change that was merged into `main` before this change and tried again since can have a later one, and the page then shows that later one.

The rule exists twice, in Ruby and in TypeScript, as the rule for open merges does today. Both have tests with the same cases.

Alternatives considered:
- *A field such as `mergeable` in the change's response.* It would keep the rule in one place. But change responses are documented and go to agents, who cannot merge, and the page would still need the workspace and the archived state. Rejected.
- *Any earlier merge into the base branch counts, not only the latest.* The page knows only the latest, so it would offer a button that the server refuses. Rejected.

### 2. `ask!` reads the latest merge once

`ask!` loads the change's latest merge once, after it has the project's lock, and decides from that record both whether a merge is open and whether nothing is left to merge. An open merge is always the latest, since none can be asked for while one is open. With two separate reads, a merge that ends between them could be seen as neither open nor done.

The refusals are errors on the merge as a whole, `merged` (naming the branch) and `branch_gone`, with texts in both locales. The merge dialog already shows such errors and stays open.

### 3. A merge into another branch keeps the button; a missing branch does not

A merge into `release` says nothing about `main`, so the change can still be merged. Once it is in its base branch, it is merged for Goalner, and merging it into yet another branch is done by hand. A missing branch can be merged nowhere, so the target does not matter.

### 4. The worker compares the whole branch first

`prepare` first asks whether the branch as a whole would change anything: whether it is an ancestor of the target, or `git merge-tree` of the two gives the target's tree without a conflict. If so, the merge is done without a commit. This comes before the strategies, and so before a fast-forward, and replaces the comparisons in `squash` and `merge`. The comparison for each commit in `rebase` stays, since it leaves out single commits that the target already has.

Only a clean result that equals the target's tree means nothing to merge. After a conflict, or anything else git cannot work out here, the strategy goes on and reports what it finds. This matters for `rebase`: when the target has the first of two commits on the same line, the branch as a whole conflicts, while rebasing leaves out the first commit and adds the second cleanly.

Tried on 2026-12-16 with git 2.50.1, in a scratch prototype run against `test/worker/merge_test.rb`: its 22 tests pass with the check, and so do new ones for the scenarios of "Check before merging". Without it, those for a branch squashed by hand and for commits that cancel out fail.

### 5. Conflicts need no `--abort`

The thread asks for `git merge --abort` or `git rebase --abort` on a conflict, so that no commits are applied. The worker starts neither command in a way that can stop halfway. A conflict shows while the result is worked out, before any branch or file has changed, so the clone is as it would be after an abort. The new check only adds another `merge-tree`, which changes neither. The scenario "Conflict" of "Check before merging" holds this down, also for unfinished operations left in the clone.

Alternative considered: *run `git merge` and `git rebase` in the clone and abort on a conflict.* It needs the target checked out, changes files before the conflict is known, and leaves the clone in the middle of a merge when the worker is killed. Rejected, as in merge-to-main-button.

## Risks / Trade-offs

- **[Someone undoes a merge in git, and Goalner still says "merged".]** → They merge by hand. Offering the button there is what could bring reverted work back unnoticed. The README says so.
- **[A branch is missing only for a while, such as while it is renamed.]** → The button does not come back; merge by hand. The branch stays in the clone unless a person deletes it.
- **[A page open in another tab keeps its button until it is reloaded.]** → The server refuses, and the dialog says why.
- **[A branch squashed by hand can still end in a conflict when `main` changed the same lines since.]** → Nothing is changed, and the button stays. Git cannot tell this from a real conflict.
- **[A branch made only of empty commits is no longer fast-forwarded into the target.]** → It would add nothing but the commits themselves.

## Migration Plan

No migration. The rule reads merges that exist, so a change already merged into `main` from Goalner loses its button at once.

Deploy Goalner, then restart the workers. A worker that was not restarted keeps today's two gaps, and its outcomes are understood as before. Rolling back brings the button back and needs nothing else.
