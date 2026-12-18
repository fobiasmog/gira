## MODIFIED Requirements

### Requirement: Changes grouped by phase
The changes screen SHALL group the open changes by their phase as the change list reports it, in the order Done, Implementing, Proposed, Exploring, Idea. Each group SHALL have a heading with the phase's name and its number of changes, and a phase with no open change SHALL have no heading. The Idea group SHALL follow the order of ideas. Other groups SHALL put changes waiting for people first, then the rest, each part newest first. The API and the MCP server SHALL list changes newest first.

#### Scenario: Order of the groups
- **WHEN** the open changes are `fix-login` in Idea, `export-csv` in Implementing, `add-labels` in Proposed, and `old-work` in Implementing with all its cards done
- **THEN** the screen shows the headings "Done" with 1, "Implementing" with 1, "Proposed" with 1 and "Idea" with 1, in that order, each over its change, and no "Exploring" heading

#### Scenario: Waiting for people first
- **WHEN** `add-labels` and `export-csv` are in Proposed, `export-csv` is newer, and only `add-labels` is waiting for people
- **THEN** the Proposed group lists `add-labels` first, then `export-csv`

#### Scenario: Newest first in a group
- **WHEN** `fix-login` and the newer `dark-mode` are in Exploring, and neither is waiting for people
- **THEN** the Exploring group lists `dark-mode` first, then `fix-login`

#### Scenario: Ideas in their order
- **WHEN** `fix-login` and the newer `dark-mode` are in Idea, and a member has moved `fix-login` above `dark-mode`
- **THEN** the Idea group lists `fix-login` first, then `dark-mode`

#### Scenario: New idea on top
- **WHEN** `fix-login` is in Idea, and a member creates `dark-mode`
- **THEN** the Idea group lists `dark-mode` first, then `fix-login`

#### Scenario: A group's last change archived
- **WHEN** a member archives `old-work`, the only change in Done, on its page, and then opens the changes screen
- **THEN** the Done heading is no longer shown, and `old-work` is listed under the archived changes

#### Scenario: The list elsewhere
- **WHEN** a client lists the open changes through the API or the MCP server
- **THEN** they come newest first, whatever their phase or their place in the order of ideas

## ADDED Requirements

### Requirement: Drag ideas on the changes screen
On the changes screen a member SHALL be able to drag an idea by its drag handle to another place in the Idea group. While dragging, the screen SHALL show where the idea will land. On drop the idea SHALL show in that place at once and the move SHALL be saved. Changes in other groups SHALL have no drag handle. Escape, a drop outside the Idea group and a drop that did not start from an idea's handle SHALL change nothing.

#### Scenario: Drag within the Idea group
- **WHEN** the Idea group lists `dark-mode`, `fix-login` and `add-tags`, and a member drags `add-tags` by its handle and drops it between `dark-mode` and `fix-login`
- **THEN** the Idea group lists `dark-mode`, `add-tags`, `fix-login`, and does so after reloading the page and for every member of the project

#### Scenario: Changes at work
- **WHEN** a member looks at the Exploring, Proposed, Implementing and Done groups
- **THEN** none of their changes has a drag handle, and none can be dragged

#### Scenario: Drop on another group
- **WHEN** a member drags `fix-login` from the Idea group and drops it on the Proposed group
- **THEN** `fix-login` stays where it was in Idea, and no request is sent

#### Scenario: Escape during a drag
- **WHEN** a member presses Escape while dragging `fix-login`
- **THEN** `fix-login` stays where it was, and no request is sent

#### Scenario: Dragging outside the handle
- **WHEN** a member presses on the name of `fix-login` and moves the pointer
- **THEN** no drag starts, and the name still leads to the change's page

#### Scenario: Moved by another member
- **WHEN** a member has the changes screen open, and another member moves `fix-login` above `dark-mode` in Idea
- **THEN** without reloading, the first member's screen lists `fix-login` above `dark-mode`

### Requirement: Failed idea moves are rolled back
If the server refuses a move made on the changes screen, or the request fails, the client SHALL put the idea back where it was and show an error message.

#### Scenario: Network failure
- **WHEN** a member drops `add-tags` above `dark-mode` while offline
- **THEN** `add-tags` goes back to where it was, and an error message is shown

### Requirement: Keyboard moves of ideas
When the name of an idea has keyboard focus on the changes screen, Alt+Up and Alt+Down SHALL move it one place up or down in the Idea group, saved like a drag. At the top or bottom of the group, and on changes in other groups, the keys SHALL do nothing. Focus SHALL stay on the idea's name, and the move SHALL be announced to screen readers with its name and its new place.

#### Scenario: Move up by keyboard
- **WHEN** a member focuses the name of `add-tags`, third in the Idea group, and presses Alt+Up
- **THEN** `add-tags` is second in Idea, its name keeps keyboard focus, and the screen reader announces "add-tags moved to place 2 in Idea"

#### Scenario: Top of the group
- **WHEN** a member focuses the name of `dark-mode`, first in the Idea group, and presses Alt+Up
- **THEN** nothing moves, and no request is sent

#### Scenario: Change at work
- **WHEN** a member focuses the name of `export-csv` in the Proposed group and presses Alt+Up
- **THEN** nothing moves, and no request is sent
