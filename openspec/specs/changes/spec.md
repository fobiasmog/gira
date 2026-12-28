# changes Specification

## Purpose

Lets a project hold many changes at once. Each change is one piece of work, planned with OpenSpec and built by agents or people, with its own tasks and its own board, and is archived when it is done. A change starts from an idea and moves through the phases Idea, Exploring, Proposed, Implementing and Done. People move it on by asking for its next step, which one agent of the project's pool takes and keeps the change for until it is archived (spec `change-requests`). A change keeps a history of who moved it, who imported it, and every request, release and block, and shows when it is waiting for people to answer in its thread.

## Requirements

### Requirement: Changes in a project
A project SHALL hold changes. Each change SHALL have a name of 1 to 100 characters made of groups of lowercase Latin letters and digits joined by single hyphens. No two open changes of a project SHALL share a name, and a new change SHALL be allowed to take the name of an archived one. A change SHALL have no start or end date, and no change SHALL be marked as the active one: every open change is shown and worked on in the same way.

#### Scenario: Several open changes
- **WHEN** TEST holds the open changes `add-labels` and `export-csv`
- **THEN** both are listed as open, and neither is marked as active

#### Scenario: Name of an open change
- **WHEN** a member creates a change named `add-labels` while TEST already holds an open change `add-labels`
- **THEN** the response is HTTP 422 with a validation error on the name, and nothing is created

#### Scenario: Name of an archived change
- **WHEN** `add-labels` is archived and a member creates a change named `add-labels`
- **THEN** TEST holds a new open change `add-labels` with no tasks, and the archived one keeps its tasks

#### Scenario: Same name in two projects
- **WHEN** TEST holds the open change `add-agents` and a member creates a change named `add-agents` in GOAL
- **THEN** GOAL gets a change of its own, and TEST's change is unchanged

### Requirement: Create a change
Members of a non-archived project SHALL be able to create a change by giving its name and, optionally, its idea (requirement "Idea of a change") and its agent (spec `change-requests`, "Agent of a change"). The response SHALL be HTTP 201 with the change, which is open, in the phase Idea, and has no tasks. An import (spec `openspec-changes`) SHALL also create a change.

#### Scenario: Create
- **WHEN** a member creates a change named `export-csv` in TEST
- **THEN** the response is HTTP 201, and TEST holds the open change `export-csv` in the phase Idea, with no tasks and no agent

#### Scenario: With an agent
- **WHEN** a member creates a change named `add-tags` in TEST with agent Fish picked
- **THEN** the response is HTTP 201, and `add-tags` is in the phase Idea with Fish picked

#### Scenario: Invalid name
- **WHEN** a member creates a change named `Export CSV`
- **THEN** the response is HTTP 422 with a validation error on the name, and nothing is created

#### Scenario: Agent through MCP
- **WHEN** a client holding agent Fish's read-write MCP token calls the create tool for TEST with the name `fix-login`
- **THEN** TEST holds the open change `fix-login`

#### Scenario: Archived project
- **WHEN** a member creates a change in an archived project
- **THEN** the response is HTTP 404 and nothing is created

### Requirement: Tasks in a change
Members SHALL be able to put a root task of the project into one of the project's open changes, move it to another open change, or take it out of its change, which leaves it in no change. A task SHALL belong to at most one change and SHALL keep its column when its change changes. A subtask SHALL belong to its parent's change and SHALL follow its parent when the parent moves. A card whose mark is in its change's tasks text (spec `openspec-changes`) SHALL stay in its change: moving it to another change or out of its change SHALL be refused with a validation error.

#### Scenario: Change of another project
- **WHEN** a client puts a task into a change id that belongs to another project
- **THEN** the request is rejected and the task's change is unchanged

#### Scenario: Archived change
- **WHEN** a client puts a task into an archived change
- **THEN** the request is rejected and the task's change is unchanged

#### Scenario: Move to another change
- **WHEN** a member moves task TEST-9, which is in "Work" in `fix-login` and has two subtasks, to `export-csv`
- **THEN** TEST-9 and its two subtasks belong to `export-csv`, TEST-9 is still in "Work", and it is no longer listed with the tasks of `fix-login`

#### Scenario: Take a task out of its change
- **WHEN** a member takes task TEST-9, which is in "Work" in `fix-login`, out of its change
- **THEN** TEST-9 belongs to no change, is still in "Work", and is shown on the board of tasks in no change (spec `project-board`)

#### Scenario: Card of tasks.md
- **WHEN** a member moves TEST-20, a card whose mark is in the tasks text of `add-labels`, to `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and TEST-20 stays in `add-labels`

### Requirement: Change task list
Members SHALL be able to list the root, non-archived tasks of one change of their project, open or archived, done ones included, ordered by column order and then by position within the column. Each listed task SHALL include its column.

#### Scenario: Tasks of a change
- **WHEN** a member lists the tasks of `export-csv`, which holds one task in "Done" and two in "To Do"
- **THEN** the two "To Do" tasks are listed first in their column order, followed by the "Done" task

#### Scenario: Change of another project
- **WHEN** a member requests, within their project, the task list of a change id that belongs to another project
- **THEN** the response is HTTP 404 and no tasks are returned

### Requirement: Change lists and statistics
Members SHALL be able to list the project's open changes, newest first, and its archived changes, most recently archived first. Each listed change SHALL include its phase (requirement "Phase of a change"), whether it is waiting for people (requirement "Waiting for people"), its number of root, non-archived tasks per column and their total, and, for an archived change, when it was archived.

#### Scenario: Change statistics
- **WHEN** a member lists the open changes of a project where `add-labels` has 2 cards in "To Do" and 1 in "Done", and its cards have 9 subtasks
- **THEN** `add-labels` is reported with counts To Do 2, Done 1 and total 3

#### Scenario: Archived changes
- **WHEN** `add-labels` was archived yesterday and `fix-login` today, and a member lists the archived changes
- **THEN** the list is `fix-login` followed by `add-labels`, each with its archive time, and neither is in the list of open changes

#### Scenario: Phase and waiting in the list
- **WHEN** a member lists the open changes while `export-csv` is in Exploring and the newest comment of its thread is agent Fish's
- **THEN** `export-csv` is listed in the phase Exploring and as waiting for people

### Requirement: Open a change
Members SHALL be able to open a change of their project by its id or by its name. A name SHALL find the project's open change of that name, and a value made only of digits SHALL be read as an id. The response SHALL contain the change's name, when it was archived or `null`, its idea, its phase, whether it is waiting for people, its task counts, its cards that are not archived, each with its subtask counts, its history (requirement "Change history"), and the paths of its files (spec `openspec-changes`, "Files of a change"). An id or name that finds no change of the project SHALL receive HTTP 404.

#### Scenario: Open by name
- **WHEN** a member opens `add-labels` in TEST
- **THEN** the response contains the change `add-labels` and its cards

#### Scenario: Idea, phase and history
- **WHEN** a member opens `export-csv`, which was created with an idea and moved to Exploring by agent Fish
- **THEN** the response contains its idea, the phase Exploring, and a history holding Fish's move to Exploring

#### Scenario: Unknown change
- **WHEN** a member opens the change `no-such-change`
- **THEN** the response is HTTP 404

#### Scenario: Archived change by name
- **WHEN** the only change named `add-labels` in TEST is archived and a member opens `add-labels`
- **THEN** the response is HTTP 404, and opening the change by its id returns it

### Requirement: Archive a change
People SHALL be able to archive an open change, whatever the state of its tasks. Archiving SHALL cancel the change's open request (spec `change-requests`), recorded as cancelled by whoever archived it, and the change's agent SHALL then be free. An archived change SHALL keep its tasks, SHALL appear only in the list of archived changes, and SHALL have no board. No task SHALL be put into an archived change. Archiving a change that is already archived SHALL leave it as it is.

#### Scenario: Archive with unfinished cards
- **WHEN** a member archives `add-labels`, which has 1 card in the done column and 3 elsewhere
- **THEN** `add-labels` is archived and listed among the archived changes, its four cards still belong to it, and none of them is shown on any board

#### Scenario: Archive with an open request
- **WHEN** agent Fish is on `export-csv` and has taken its implement request, and a member archives `export-csv`
- **THEN** `export-csv` is archived, the implement request is cancelled by the member, and Fish is free

#### Scenario: Archive twice
- **WHEN** a client archives `add-labels`, which was archived yesterday
- **THEN** the request succeeds and its archive time is still yesterday's

### Requirement: Tasks name their change
Tasks in lists and in task details SHALL include the change they belong to, with its id and name, or `null` for a task in no change. They SHALL also say whether the task's mark is in its change's tasks text (spec `openspec-changes`).

#### Scenario: Card of a change
- **WHEN** a member opens TEST-20, a card created by importing `add-labels`
- **THEN** the response names the change `add-labels` and says that TEST-20 is marked in its tasks text

#### Scenario: Task added by hand to a change
- **WHEN** a member opens TEST-30, which was created on the board of `add-labels`
- **THEN** the response names the change `add-labels` and says that TEST-30 is not marked in its tasks text

#### Scenario: Task in no change
- **WHEN** a member opens a task that belongs to no change
- **THEN** its change is `null`

### Requirement: Idea of a change
A change SHALL have an idea: Markdown text of at most 100,000 characters, stored and returned exactly as written, or `null`. Members SHALL be able to give the idea when they create a change, and to set, change or clear it while the change is in the phase Idea (requirement "Phase of a change"). While the change is in the phase Exploring, people, as opposed to agents (spec `agents`), SHALL also be able to set, change or clear it, and doing so SHALL restart exploring (spec `change-requests`, "Restart exploring"). Giving a change the idea it already has SHALL change nothing. Changing the idea of a change in any other phase or of an archived change, an agent changing the idea of a change in Exploring, and changing the idea of a change in Exploring in the same update as a move to another phase or a change of its agent SHALL be refused with a validation error and SHALL change nothing. A change created by an import (spec `openspec-changes`) SHALL have no idea.

#### Scenario: Create with an idea
- **WHEN** a member creates the change `export-csv` with the idea "People want a project's tasks as CSV for weekly reports."
- **THEN** TEST holds the open change `export-csv`, in the phase Idea, with that idea

#### Scenario: Edit before exploring
- **WHEN** a member changes the idea of `export-csv`, which is in the phase Idea
- **THEN** opening `export-csv` returns the new idea

#### Scenario: Edit while exploring
- **WHEN** agent Fish moved `export-csv` to Exploring, and a member then changes its idea
- **THEN** opening `export-csv` returns the new idea, and exploring `export-csv` has restarted

#### Scenario: Same idea
- **WHEN** Fish has taken the explore request of `export-csv`, and a member sends the idea that `export-csv` already has
- **THEN** the idea is unchanged, the explore request stays taken by Fish, and nothing is added to the history of `export-csv`

#### Scenario: Fixed once exploring starts
- **WHEN** agent Fish moved `export-csv` to Exploring, and Fish then changes its idea
- **THEN** the response is HTTP 422 with a validation error on the idea, the idea is unchanged, and exploring has not restarted

#### Scenario: Idea and phase together
- **WHEN** a member changes the idea of `export-csv`, which is in Exploring, and moves it to Proposed in the same update
- **THEN** the response is HTTP 422 with a validation error, and the idea and the phase are unchanged

#### Scenario: Fixed once proposed
- **WHEN** `export-csv` is in Proposed, and a member changes its idea
- **THEN** the response is HTTP 422 with a validation error on the idea, and the idea is unchanged

#### Scenario: Idea too long
- **WHEN** a member creates a change with an idea of 100,001 characters
- **THEN** the response is HTTP 422 with a validation error on the idea, and nothing is created

### Requirement: Phase of a change
A change SHALL be in one of the phases Idea, Exploring, Proposed, Implementing and Done, in that order. A change created by a member SHALL start in Idea, and a change created by an import SHALL start in Proposed (spec `openspec-changes`). Members SHALL be able to move an open change to Idea, Exploring, Proposed or Implementing, from any phase. A change in Implementing SHALL be reported in the phase Done while it has at least one card and all of its cards are in the done column, and SHALL be reported in Implementing again as soon as one of its cards is not. Here a card is a root task of the change that is not archived. Moving a change to Done, or moving an archived change to any phase, SHALL be refused with a validation error and SHALL change nothing. An archived change SHALL keep the phase it had.

#### Scenario: New change
- **WHEN** a member creates the change `export-csv`
- **THEN** `export-csv` is in the phase Idea

#### Scenario: Agent moves the phase
- **WHEN** a client holding agent Fish's read-write MCP token moves `export-csv` to Exploring
- **THEN** `export-csv` is in the phase Exploring

#### Scenario: Back to an earlier phase
- **WHEN** a member moves `export-csv`, which is in Proposed, to Exploring
- **THEN** `export-csv` is in the phase Exploring

#### Scenario: Done
- **WHEN** `add-labels` is in Implementing and the last of its 4 cards is moved to the done column
- **THEN** `add-labels` is reported in the phase Done

#### Scenario: Out of Done
- **WHEN** a card of `add-labels`, which is reported in Done, is moved out of the done column
- **THEN** `add-labels` is reported in the phase Implementing

#### Scenario: Implementing without cards
- **WHEN** a member moves `fix-login`, which has no cards, to Implementing
- **THEN** `fix-login` is reported in the phase Implementing

#### Scenario: Done cannot be chosen
- **WHEN** a member moves `export-csv` to Done
- **THEN** the response is HTTP 422 with a validation error on the phase, and the phase is unchanged

#### Scenario: Archived change
- **WHEN** a member moves the archived change `fix-login` to Exploring
- **THEN** the response is HTTP 422 with a validation error, and its phase is unchanged

### Requirement: Change history
Goalner SHALL record for each change every move to another phase (requirement "Phase of a change"), every import (spec `openspec-changes`), every request asked for, taken, finished and cancelled, every release of its agent, every block for a full context, every restart of exploring (spec `change-requests`), and every reopening (requirement "Reopen a change"), each with who made it and when; for an import, the paths of the files it brought, `tasks.md` included; for a request, its kind and, once finished, whether it was done or failed; and for a release, the agent released. Being reported in Done or leaving Done SHALL NOT be recorded, and moving a change to the phase it is in SHALL record nothing. Opening a change SHALL return its history, oldest first.

#### Scenario: Phase moves
- **WHEN** agent Fish moves `export-csv` to Exploring and later a member moves it to Implementing
- **THEN** the history of `export-csv` lists Fish's move to Exploring followed by the member's move to Implementing, each with its time

#### Scenario: Import
- **WHEN** Fish imports `export-csv`, which is in Exploring, with a proposal, the spec `export` and a tasks text
- **THEN** the history lists the import by Fish with the files `proposal.md`, `specs/export/spec.md` and `tasks.md`, and Fish's move to Proposed

#### Scenario: Same phase
- **WHEN** a member moves `export-csv`, which is in Proposed, to Proposed
- **THEN** nothing is added to its history

#### Scenario: A request from start to end
- **WHEN** a member asks for an explore request on `export-csv`, Fish takes it and later finishes it as done
- **THEN** the history lists, in order, the member asking for exploring, Fish taking it, Fish's move to Exploring, and Fish finishing it as done

#### Scenario: Release
- **WHEN** Fish is on `export-csv`, and a member releases Fish
- **THEN** the history lists the member releasing Fish

#### Scenario: Block
- **WHEN** Fish is on `export-csv` and reports that its context is full
- **THEN** the history lists that Fish's context is full and the change is blocked

#### Scenario: Restart
- **WHEN** Fish has taken the explore request of `export-csv`, and a member changes its idea
- **THEN** the history lists, in order, the member's restart of exploring, the explore request cancelled by the member, and the member asking for exploring

#### Scenario: Reopened
- **WHEN** a member reopens the archived change `export-csv`
- **THEN** its history lists the member reopening it

### Requirement: Waiting for people
An open change SHALL be waiting for people when it is blocked (spec `change-requests`, "Full context"), or when it has no open request (spec `change-requests`) and the newest comment of its thread (spec `comments`, "Comment on a change") was written by an agent (spec `agents`). Otherwise a change without comments, a change whose newest comment was written by a person, a change with an open request, and an archived change SHALL NOT be waiting.

#### Scenario: Agent asked
- **WHEN** Fish's comment "Should archived tasks go into the file?" is the newest comment of the thread of `export-csv`, and `export-csv` has no open request
- **THEN** `export-csv` is waiting for people

#### Scenario: Answered
- **WHEN** a member then replies "No." on `export-csv`
- **THEN** `export-csv` is not waiting for people

#### Scenario: No thread
- **WHEN** the change `fix-login` has no comments
- **THEN** `fix-login` is not waiting for people

#### Scenario: Request open
- **WHEN** Fish's comment is the newest on `export-csv`, and a member asked for an implement request without a comment
- **THEN** `export-csv` is not waiting for people while the request is open

#### Scenario: Blocked
- **WHEN** Fish has taken the implement request of `export-csv`, and `export-csv` is blocked because Fish's context is full
- **THEN** `export-csv` is waiting for people, although its request is open

### Requirement: Base branch of a change
A change SHALL have a base branch: the branch its work starts from. For now, every change's base branch SHALL be `main`, whether a member or an import (spec `openspec-changes`) created it, and members SHALL NOT be able to choose or change it. Change lists and opening a change SHALL include the base branch.

#### Scenario: Created by a member
- **WHEN** a member creates `export-csv` in TEST
- **THEN** opening `export-csv` shows the base branch `main`

#### Scenario: Created by an import
- **WHEN** a client imports the OpenSpec change `add-tags` into TEST
- **THEN** `add-tags` has the base branch `main`

#### Scenario: Another branch given
- **WHEN** a member creates `fix-login`, and the request also gives the base branch `release/2.0`
- **THEN** `fix-login` has the base branch `main`

### Requirement: Merges in the change history
A change's history (requirement "Change history") SHALL also record every merge (spec `change-merges`) asked for, done, failed and cancelled, at its time, with its target branch and strategy, and with the commit of a merge that is done or the reason of one that failed. An entry SHALL name who asked for the merge or, for a cancelled one, who cancelled it.

#### Scenario: Merged
- **WHEN** a member asks to merge `export-csv` into `main`, and the merge is done with the commit `a1b2c3…`
- **THEN** the history lists the member asking for the merge into `main`, followed by the merge as done with that commit

#### Scenario: Cancelled with its archive request
- **WHEN** a merge of `export-csv` waits for its archive request, as merges asked for together with archiving before the two were separate steps do, and Fish finishes that request as failed
- **THEN** the history lists Fish failing the archive request and the merge as cancelled by Fish

### Requirement: Order of ideas
A project's ideas, its open changes in the phase Idea, SHALL have one order, shared by all its members and saved. A change that becomes an idea, created as one or moved back to Idea, SHALL come first. A change that moves out of Idea or is archived SHALL leave the order, and the others SHALL keep theirs. Each listed or opened change SHALL include its place, counted from 0, or `null` when it is not an open idea. The list of open changes SHALL stay newest first.

#### Scenario: New idea first
- **WHEN** TEST's ideas are `add-labels` at place 0 and `export-csv` at place 1, and a member creates `fix-login`
- **THEN** `fix-login` is at place 0, `add-labels` at place 1 and `export-csv` at place 2

#### Scenario: An idea leaves the order when work starts
- **WHEN** the ideas are `add-labels` at place 0, `export-csv` at place 1 and `fix-login` at place 2, and agent Fish takes the explore request of `export-csv`
- **THEN** `export-csv` is in Exploring with no place, `add-labels` is at place 0 and `fix-login` at place 1

#### Scenario: Imported change has no place
- **WHEN** agent Fish imports the OpenSpec change `dark-mode`, which TEST does not hold yet
- **THEN** TEST holds `dark-mode` in Proposed with no place, and every idea keeps its place

#### Scenario: Moved back to Idea
- **WHEN** `export-csv` is in Exploring, `add-labels` is the only idea, and a member moves `export-csv` to Idea
- **THEN** `export-csv` is at place 0 and `add-labels` at place 1

#### Scenario: Archived idea leaves the order
- **WHEN** `add-labels` is at place 0, `export-csv` at place 1 and `fix-login` at place 2, and a member archives `export-csv`
- **THEN** `add-labels` is at place 0 and `fix-login` at place 1, and `export-csv` is listed among the archived changes with no place

#### Scenario: The list stays newest first
- **WHEN** a member has moved the idea `add-labels` above the newer idea `export-csv`, and a client lists the open changes
- **THEN** the list is `export-csv` at place 1, then `add-labels` at place 0

### Requirement: Move an idea in the order
A member SHALL be able to move an idea of their project to just before, or just after, another idea of the project, naming exactly one of the two. The other ideas SHALL keep their order. Moving a change that is not an open idea, or naming a change that is not an open idea of the project, the moved change itself, both or neither, SHALL receive HTTP 422 and change nothing.

#### Scenario: Before another idea
- **WHEN** the ideas are `add-labels`, `export-csv`, `fix-login`, in that order, and a member moves `fix-login` before `export-csv`
- **THEN** the order is `add-labels`, `fix-login`, `export-csv`

#### Scenario: After another idea
- **WHEN** the ideas are `add-labels`, `export-csv`, `fix-login`, in that order, and a member moves `add-labels` after `export-csv`
- **THEN** the order is `export-csv`, `add-labels`, `fix-login`

#### Scenario: Refused move
- **WHEN** a member moves the idea `fix-login` before `old-work`, which is in Proposed, before `fix-login` itself, or both before `add-labels` and after `export-csv`
- **THEN** each request receives HTTP 422, and the order is unchanged

#### Scenario: Not an idea
- **WHEN** a member moves `old-work`, which is in Implementing, before the idea `add-labels`
- **THEN** the response is HTTP 422, and nothing changes

#### Scenario: Not a member
- **WHEN** a user who is not a member of TEST moves one of its ideas
- **THEN** the response is HTTP 404, and nothing changes

### Requirement: Moving an idea needs a session
Moving an idea in the order SHALL need a session: it SHALL NOT be opened to API tokens (spec `api-tokens`, "Endpoints available to tokens") and SHALL NOT be part of the API document, so the MCP server SHALL offer no tool for it.

#### Scenario: Token
- **WHEN** a client holding a read-write API token for TEST moves the idea `export-csv` before `add-labels`
- **THEN** the response is HTTP 403, and the order is unchanged

#### Scenario: MCP tools
- **WHEN** an agent lists the tools of the MCP server
- **THEN** no tool moves an idea in the order, and the change tools list each change with its place

### Requirement: Agents do not archive changes
An agent (spec `agents`) SHALL NOT archive a change: its attempt SHALL be refused with HTTP 403 and SHALL change nothing. A person SHALL be able to, also with an API token, whether or not the specs are archived or the branch is merged.

#### Scenario: Agent archives
- **WHEN** agent Fish archives `export-csv` with its token
- **THEN** the response is HTTP 403, and `export-csv` is still open

#### Scenario: Person with a token
- **WHEN** a member archives `export-csv` with their read-write API token
- **THEN** `export-csv` is archived

### Requirement: Specs of a change archived
The specs of a change SHALL count as archived once an archive request of it (spec `change-requests`) was finished as done, and from then on. Opening a change SHALL say whether they are. It SHALL NOT change the change's phase.

#### Scenario: Archived by its agent
- **WHEN** Fish finishes the archive request of `export-csv`, which is in Done, as done, and a member opens `export-csv`
- **THEN** the response says that its specs are archived, and that it is open and in Done

#### Scenario: Archive request failed
- **WHEN** Fish finishes the only archive request of `export-csv` as failed
- **THEN** opening `export-csv` says that its specs are not archived

### Requirement: Reopen a change
A signed-in member SHALL be able to reopen an archived change of which something is left to merge (spec `change-merges`, "Whether something is left to merge"). The change SHALL then be open, with its tasks, thread, merges and the phase it had, and with no agent. Reopening an open change SHALL leave it as it is. A request made with any token SHALL receive HTTP 403.

#### Scenario: After a conflict
- **WHEN** the latest merge of the archived change `export-csv` failed with a conflict, and a member reopens it
- **THEN** `export-csv` is open in Done with no agent, its specs are still archived, its thread takes comments, and a member can ask for a merge

#### Scenario: With a token
- **WHEN** agent Fish reopens `export-csv` with its token
- **THEN** the response is HTTP 403, and `export-csv` stays archived

### Requirement: Changes that cannot be reopened
Reopening SHALL be refused with a validation error, and SHALL change nothing, when nothing is left to merge of the change, or when an open change of the project has its name.

#### Scenario: Merged
- **WHEN** a member reopens the archived change `export-csv`, which was merged into its base branch
- **THEN** the response is HTTP 422 with a validation error, and `export-csv` stays archived

#### Scenario: Name taken
- **WHEN** a member reopens the archived change `export-csv` while another change named `export-csv` is open
- **THEN** the response is HTTP 422 with a validation error that names the open change, and nothing changes
