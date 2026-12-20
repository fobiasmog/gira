# Design

## Context

See proposal.md for why. What this design builds on:

- **The archive button is a split button only for this.** `ChangePage.vue` renders the step button of Done as a `SplitButton` with `archiveChoices`: "Archive and sync specs", plus `MERGE_CHOICES` when the change has a workspace. Every other step is a plain button that calls `askStep`. `askable.label` is already `archiveAndSync` in Done (`composables/changes.ts`).
- **The merge panel already offers merging after archiving.** `ChangeMerge.vue` shows a `SplitButton` with "Merge" and "Rebase and merge" on an archived change when `canMerge` holds. Both the panel and the archive button open the same `MergeDialog`.
- **The dialog asks for archiving when the change is open.** `MergeDialog.vue` switches its title, its texts and the comment note on `change.archived_at === null`. It shows the squash checkbox for `merge` only. `mergeStrategy(choice, squash)` turns the choice and the box into `squash`, `merge` or `rebase`, and `ChangePage#askMerge` saves the box only when the strategy is not `rebase`.
- **The server takes both.** `ChangeMerge.ask!` asks for the archive request too when the change is open, with the optional comment, and links the merge to it (`change_request_id`). `take!` takes only merges of archived changes, and `ChangeRequest#close!` cancels the linked merge when the request ends in any way other than done.
- **The worker knows three strategies.** `GoalnerWorker::Merge#squash` writes one commit with the target as its only parent and the merged tree. Nothing on the page or in the thread shows a merge's strategy.

## Goals / Non-Goals

**Goals:**
- One place to merge, the archived change's merge panel, and one dialog that does not depend on the phase.
- No new strategy, so the server's API and the worker stay as they are.

**Non-Goals:**
- Removing the link between merges and archive requests, or any migration.
- Remembering which choice of the merge button a member last used.

## Decisions

### 1. The server refuses an open change first

`ask!` adds an error on the merge as a whole, `not_archived`, when the change is not archived, and no longer asks for an archive request. The texts go in `config/locales/en.yml` and `ru.yml`, such as "Archive the change first: only an archived change can be merged". The other checks still run and add their errors, as they do today, so a dialog shows everything at once.

The `comment` keyword and the controller's `comment_param` go too, with the `comment_archived` error. A comment only ever went with the archive request. Rails ignores a parameter the controller no longer reads, so a page left open from before that still sends one gets the `not_archived` refusal for an open change, and nothing for an archived one.

Alternative considered: *keep asking for the archive request from the API and only drop it from the page.* The thread chose to refuse it on the server too (question 1). Rejected.

### 2. Merges asked for before stay as they are

`belongs_to :change_request`, the archived filter in `take!` and the cancel in `ChangeRequest#close!` stay. A merge that waits for an archive request when this change is deployed still runs once the change is archived, or is cancelled with the request, as the thread was told. Their comments say that `ask!` no longer links new merges. The specs keep the scenarios that describe such merges: `change-merges` "Take a merge" and "Cancel a merge", and the reworded "Cancelled with its archive request" in `changes`. The page keeps its "archiving" state of a merge for them.

Alternative considered: *a migration that cancels such merges, and drop the link and its code.* It would cancel something a member asked for, with no one to name as having cancelled it. Rejected for now. A later change can remove the code once no such merge is left.

### 3. The archive button becomes the plain step button

`archiveChoice`, `archiveChoices` and `pressArchive` go, and so does resetting the choice when the page changes. The `v-else` branch already renders `changePage.steps.archiveAndSync` and calls `askStep`, so the `SplitButton` branch is simply removed. The texts `archiveWays`, `archiveAnd.*`, `mergeSteps.archiveFirst` and `mergeSteps.comment` go from `en.ts` and `ru.ts`.

### 4. A ticked box is `squash`, from either choice

`mergeStrategy(choice, squash)` returns `squash` when the box is ticked, and the choice otherwise. A rebase of the change squashed into one commit is the commit `squash` already writes: the merged tree, the target as its only parent, and the squash message. A new strategy would give the same commit under another name. The worker, the API and the change responses stay as they are, and nothing shown depends on the strategy.

Alternative considered: *a strategy `rebase_squash`.* It is the same result, and needs a migration of the strategies, a worker that knows it, and a restart of every worker. Rejected.

### 5. One saved box for both dialogs

`MergeDialog` shows the checkbox for both choices, set from `me.profile.squash_merges`. `askMerge` saves `strategy === "squash"` after every merge it asks for. With the box ticked that is true. With it unticked the strategy is `merge` or `rebase`, which is false. The profile field keeps its name and meaning (spec `user-profile`, "Squash choice"), so nothing changes in the API.

### 6. The dialog's text follows the strategy

The line on what will happen is chosen by the strategy the choice and the box give: `mergeSteps.squash` ("All of {branch} goes onto the target branch as one commit, with no merge commit"), `mergeSteps.merge` ("The commits of {branch} are merged into the target branch") and `mergeSteps.rebase` (today's text). The title uses `mergeOnly.{choice}`, as on an archived change today. The `withComment` prop and the `archiving` branch go.

## Risks / Trade-offs

- [A page opened before the deploy still offers "Archive and merge"] → The server refuses it with `not_archived`, and the dialog shows the refusal and stays open. Reloading the page shows the new buttons.
- [Two ways to one result: "Merge" and "Rebase and merge" with the box ticked both squash] → The thread chose this (comment of 2026-12-19). The dialog says "one commit" in both, so the member sees what they get.
- [Members who relied on "Archive and merge" lose a click] → That is the point of the change: archiving is reviewed in the thread before anything is merged.

## Migration Plan

Deploy as usual: no migration, and workers need no restart. Merges already waiting for an archive request finish or are cancelled as before (decision 2). Rolling back brings the arrow back, and no data changes either way.
