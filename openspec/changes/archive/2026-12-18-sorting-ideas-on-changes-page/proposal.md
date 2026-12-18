# Proposal

## Why

The changes screen groups open changes by phase. Inside a group, changes waiting for people come first, then the rest newest first, and nobody can change that order. People want to arrange their ideas themselves, so that the Idea group reads in the order they mean to take them on. They asked to drag ideas into that order. Changes already in some phase of work keep their automatic order (thread of this change).

## What Changes

- The ideas of a project (its open changes in the phase Idea) get one shared order that is saved. A change created as an idea, or moved back to Idea, goes to the top. A change leaves the order when it moves out of Idea or is archived, and the rest close up. No other change has a place.
- Each listed change says where it stands in that order (`position`), or `null` when it is not an open idea. The API and MCP list of open changes stays newest first.
- A new session-only endpoint moves an idea just before or just after another idea of the project. It is not opened to API tokens and is not in the API document, so no MCP tool is added.
- On the changes screen, the Idea group lists its changes in that order. The waiting-first rule no longer applies in the Idea group, and the waiting marker still shows. The other groups keep their order: waiting for people first, then newest first.
- On the changes screen, a member can drag an idea by its handle to another place in the Idea group. The idea shows in its new place at once and the move is saved. A failed save puts it back and shows an error. Escape, drops outside the Idea group and drops from elsewhere change nothing. Changes in other groups have no handle.
- With an idea's name focused, Alt+Up and Alt+Down move it one place in the Idea group. Focus stays on it, and screen readers hear its new place. The keys do nothing on changes in other groups.
- The archived list, the board's change tabs and the order of the API list do not change.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `changes`: ideas get a shared, saved order. Changes enter it on top when they become ideas and leave it when they stop being ideas. Listed changes carry their place, and members can move an idea before or after another (session only).
- `web-client`: the Idea group on the changes screen follows the order of ideas, and its ideas can be reordered by dragging or by keyboard. The other groups keep waiting-first and newest-first.

## Impact

- **Database**: a migration adds a nullable `position` to `changes`. The open ideas of each project are numbered newest first from 0, which keeps today's order apart from waiting-first. Every other change gets `null`.
- **Models**: `Change` keeps contiguous positions among its project's open ideas with `acts_as_list`, as `Status` and `Task` do. A save callback puts a change on top when it becomes an open idea and takes it out when it stops being one.
- **API**: new `PUT|PATCH /api/projects/:project_id/changes/:id/placement` (session only). `ChangeSerializer` adds `position`, and `docs/openapi.yaml` documents it on `ChangeFields`. The MCP `listChanges` and `showChange` output gains the field, and no tool is added.
- **Frontend**: `ChangesPage.vue`, `stores/changes.ts`, `composables/changes.ts` (`phaseGroups`), `api/changes.ts`, `api/types.ts`, `composables/useDragSort.ts` (a `change` drag group) and the i18n strings in `en.ts` and `ru.ts`.
- **Tests**: model, controller and API document tests for the order and the endpoint; frontend unit tests for grouping and the store's move; a system test that drags and keyboard-moves an idea.
