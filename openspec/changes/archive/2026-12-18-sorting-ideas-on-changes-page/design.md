# Design

## Context

See proposal.md for why. The relevant code today:

- `Api::Projects::ChangesController#index` lists open changes `newest_first`. `phaseGroups` in `app/frontend/composables/changes.ts` splits them by reported phase, putting waiting-for-people changes first and keeping the API's order otherwise.
- `changes` has no order column. Board columns (`Status`) and cards (`Task`) keep contiguous positions from 0 with `acts_as_list`, and archived tasks leave their list (`remove_from_list`, position `nil`).
- A change's phase moves in a few places, and each one already holds the project's lock:
  - creation (`ChangesController#create` and `Change::Import`, which starts new changes in Proposed);
  - `ChangesController#update` (`move_to!`, including back to Idea);
  - taking an explore request (`ChangeRequest.take!`, Idea to Exploring);
  - an import (to Proposed);
  - `Change#archive!`.
- Board dragging uses native HTML drag and drop through `useDragSort` (handles, containers, drop indicator, document guard against foreign drops). Moves run through `useBoardMove`, which renders at once, saves, and on failure shows `board.moveFailed` after the store restores its snapshot. `useKeyboardMoves` does Alt+arrow moves and announces them through `ui.announce`.
- The changes screen reloads the open changes and agents every 15 seconds (`store.refresh`), and drops a refresh that a `load` overtook (the `loads` counter).
- The MCP server builds one tool per operation of `docs/openapi.yaml`. `OpenapiParityContract` checks that the token-opened actions and the document match. Session-only actions, such as merges and request output, are left out of both.

## Goals / Non-Goals

**Goals:**
- One saved order of a project's ideas, kept contiguous under concurrent moves and phase changes.
- Reorder the Idea group by drag and by keyboard, reusing the board's drag and move code.
- No change to how the other groups, the API, MCP and the board tabs order changes.

**Non-Goals:**
- Ordering changes at work (Exploring, Proposed, Implementing, Done) by hand, or ordering archived changes.
- An order for each member, or a "Sort by" menu.
- Moving a change to another phase by dragging it to another group.
- A token or MCP way to reorder ideas.
- A way to reorder on touch browsers without native drag and drop. The board falls back to the status control there; the changes screen has no such fallback.

## Decisions

### 1. `position` on `changes`, held only by open ideas

`Change` gets `acts_as_list scope: :project, top_of_list: 0, add_new_at: nil`, so a new change is not put in the list by itself. One save callback keeps the list equal to the project's open ideas:
- A change that is an open idea and not in the list goes in at 0 (`insert_at(0)`). This covers a change created as an idea and one moved back to Idea.
- A change in the list that is no longer an open idea leaves it (`remove_from_list`), and the rest close up. This covers taking the explore request, any other phase move, an import that moves an idea to Proposed, and archiving.

Every other change has `position: nil`. A check constraint, `position IS NULL OR (phase = 'idea' AND archived_at IS NULL)`, keeps it so. All these saves already run under the project's lock, so two of them cannot interleave.

*Alternatives:*
- **One order over all open changes, used only by the Idea group.** Rejected: positions on changes at work would mean nothing, and every phase move would carry an order nobody can see or set.
- **`scope: [:project_id, :phase]`.** Rejected for the same reason: it keeps a list for every phase.
- **Fractional ranks.** Not used: the project keeps contiguous integers everywhere, and a project has tens of ideas.

### 2. Relative moves: `before` or `after` another idea

`PUT|PATCH /api/projects/:project_id/changes/:id/placement` takes exactly one of `before` or `after`, each the id of another open idea of the project. Under the project's lock, the server takes the other ideas in order, finds the named one, and calls `insert_at` with its index, plus 1 for `after`. It answers 200 with the moved change (`ChangeSerializer`). The errors return 422 through the usual `ValidationFailed` envelope, with the error on `before` or `after` (or on `base` when the moved change is not an open idea): a missing, foreign, non-idea or self neighbour, both or neither, or a change to move that is not an open idea. A change that is not found returns 404, as elsewhere.

The client's list can be up to 15 seconds old. A neighbour id still means the right thing after ideas were added, explored or archived since the last refresh. An absolute index, like the board's, would not.

### 3. Session only, not in the API document

The placements controller does not call `allow_token_access`, so tokens get 403 (spec `api-tokens`). It is not added to `docs/openapi.yaml`, so the parity contract holds and the MCP server gains no tool. The order is how people arrange their screen, and agents have no step that needs it.

### 4. `position` in change JSON; lists stay newest first

`ChangeSerializer#as_json` adds `position` (an integer for an open idea, otherwise `null`), so lists, details and the board payload carry it. `ChangeFields` in `docs/openapi.yaml` gains a required `position: integer | null` with a description. `ChangesController#index` keeps `newest_first`.

### 5. Client: the Idea group sorts by position, the rest as before

`phaseGroups` sorts the Idea group by `position` and leaves the other groups as they are: waiting first, then the given order, which is newest first. The store keeps `open` in the API's order. The comment citing the spec and the tests change with it.

`moveChange(projectId, changeId, toIndex)` takes the index within the Idea group once the idea is taken out, as `DragMove.toIndex` is.
- It finds the neighbour: the other idea at `toIndex` as `before`, or else the last other idea as `after`.
- It snapshots `open`, gives the ideas their new positions from 0, and bumps `loads`, so that a refresh already in flight is dropped and cannot put the old order back.
- It saves, and on failure restores the snapshot and rethrows.

The screen runs it through `useBoardMove`, which brings the view transition and the existing error toast.

### 6. Dragging: only the Idea group is a container

`useDragSort` gains the group `"change"`. On `ChangesPage.vue`, only the Idea group's `<ul>` is bound as a container, and only its `<li>`s carry `data-drag-item="change"`, `data-drag-id` and a `drag_indicator` handle at the start of the header, as in the board list (`aria-hidden`, title "Move {name}"). Other groups have neither handles nor a container. A drop there is not taken by any container, so the document guard swallows it and nothing is sent. The page draws `indicatorIn("idea", ids)` as a drop-indicator `<li>`. The task rows inside a change are not draggable here, and the `change` group's selectors do not match them.

### 7. Keyboard: Alt+Up and Alt+Down on an idea's name

A `keydown` handler on the name links of ideas only moves the idea by one through `moveChange`. It does nothing at either end and sends no request. After the render, it puts focus back on `[data-drag-id="<id>"] .change__name` and announces `changes.ideaMovedTo` ("{name} moved to place {position} in Idea"). A visually hidden hint, `changes.keyboardHint`, is linked to each idea's name with `aria-describedby`. The strings go in `en.ts` and `ru.ts`.

## Risks / Trade-offs

- [Two members move ideas at the same time] → The project's lock keeps positions contiguous, and the last move wins. Each screen picks up the result on its next refresh, within 15 seconds.
- [The neighbour left Idea since the last refresh] → The server answers 422. The client puts the idea back, shows the move error, and the next refresh brings a fresh list.
- [A save path that changes the phase without the callback, such as `update_columns`] → None does today. The check constraint turns such a slip into an error rather than a stale position.
- [A refresh lands mid-drag] → Items are keyed by id, and the drop index is measured from the DOM at drop time, so the drop still lands where the indicator was.
- [Touch browsers without native drag and drop] → Same native support as the board (spec `board-drag-and-drop`, "Touch devices"), with no fallback on the changes screen; see Non-Goals.

## Migration Plan

1. The migration adds `changes.position` (integer, nullable), an index on `[project_id, position]`, and the check constraint from decision 1.
2. In the same migration, a window function numbers each project's open ideas newest first from 0 (`ROW_NUMBER() OVER (PARTITION BY project_id ORDER BY created_at DESC, id DESC) - 1` over `phase = 'idea' AND archived_at IS NULL`), so today's order, minus waiting-first, is where everyone starts. Every other change stays `NULL`.
3. Rollback removes the constraint, the index and the column. The client sorts the Idea group by `position`, so roll it back together with the server.

There is no unique index on `[project_id, position]`, because `acts_as_list` shifts rows one statement at a time.
