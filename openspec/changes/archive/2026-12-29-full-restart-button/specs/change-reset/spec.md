# Spec Delta

## Purpose

Lets people take a change back to its initial state, only its idea, when an attempt at it went wrong, so that work can start over with no files, thread, branch or conversation of the abandoned attempt.

## ADDED Requirements

### Requirement: Reset a change
Members SHALL be able to reset an open change that is past the phase Idea, whether or not it has an agent, an open request or a block. A reset SHALL happen in one step: all of it or nothing. The response SHALL be HTTP 200 with the change as it then is. Resetting a change in Idea or an archived change SHALL be refused with a validation error and SHALL change nothing.

#### Scenario: Reset while implementing
- **WHEN** a member resets `export-csv`, which is in Implementing
- **THEN** the response is HTTP 200, and `export-csv` is an open change in the phase Idea with no request

#### Scenario: Reported as done
- **WHEN** a member resets `add-labels`, which is reported in Done and is not archived
- **THEN** `add-labels` is in the phase Idea

#### Scenario: Already an idea
- **WHEN** a member resets `add-tags`, which is in Idea
- **THEN** the response is HTTP 422 with a validation error, and `add-tags` is unchanged

#### Scenario: Archived change
- **WHEN** a member resets the archived change `fix-login`
- **THEN** the response is HTTP 422 with a validation error, and `fix-login` keeps its cards, thread and history

### Requirement: What a reset deletes
A reset SHALL permanently delete the change's comments with their attachments, its history, its requests with their output and tool results, its merges, its OpenSpec files, and its tasks text with who imported it and when. It SHALL leave no entry about itself.

#### Scenario: Nothing left of the attempt
- **WHEN** a member resets `export-csv`, which has comments, finished requests with output, and an imported proposal and tasks text, and opens it
- **THEN** its thread, history and files are empty, its tasks text, importer and import time are `null`, and it has no request

#### Scenario: Old request
- **WHEN** `export-csv` was reset, and a client asks for the output of one of its earlier requests
- **THEN** the response is HTTP 404

### Requirement: Cards of a reset change
A reset SHALL permanently delete every task of the change, with its subtasks, comments and attachments: cards made by an import, cards added by hand, and archived tasks. The numbers of deleted tasks SHALL NOT be given to other tasks.

#### Scenario: Cards deleted
- **WHEN** `export-csv` has the imported card TEST-20 and the card TEST-30 added by hand, each with subtasks, and a member resets `export-csv`
- **THEN** opening TEST-20, TEST-30 or any of their subtasks returns HTTP 404, and `export-csv` has no cards

#### Scenario: Other tasks
- **WHEN** a member resets `export-csv` while `add-labels` has cards, and TEST-9 is in no change
- **THEN** the cards of `add-labels` and TEST-9 are unchanged

#### Scenario: Numbers not used again
- **WHEN** the newest task of TEST was TEST-30, a reset deleted it, and a member creates a task
- **THEN** the new task is TEST-31

### Requirement: What a reset keeps
A reset SHALL keep the change's id, name, idea, base branch and creation time. The change SHALL come first in the order of ideas (spec `changes`, "Order of ideas"), and its idea SHALL be editable as that of any change in Idea.

#### Scenario: Idea kept
- **WHEN** a member resets `export-csv`, whose idea is "Tasks as CSV.", while `add-tags` is the only idea
- **THEN** `export-csv` has the same id and the idea "Tasks as CSV.", is at place 0, and `add-tags` is at place 1

#### Scenario: Edit after a reset
- **WHEN** a member changes the idea of `export-csv` after resetting it
- **THEN** the idea is saved, and no request is created

### Requirement: Agent of a reset change
When a change has an agent, picked or on it, a reset SHALL leave that agent picked and not on the change (spec `change-requests`, "Agent of a change"), and SHALL end the change's block. A reset SHALL NOT ask for any step.

#### Scenario: Agent stays picked
- **WHEN** Fish is on `export-csv`, which is blocked, and a member resets it
- **THEN** Fish is picked for `export-csv` and not on it, the change is not blocked, and members can pick another agent

#### Scenario: Reset during a step
- **WHEN** Fish has taken the implement request of `export-csv`, a member resets `export-csv`, and Fish takes a request
- **THEN** the take does not return the deleted request, and Fish can be given a request of another change

#### Scenario: Finishing a deleted request
- **WHEN** Fish finishes the implement request of `export-csv` after a member reset `export-csv`
- **THEN** the response is HTTP 404, and no comment is posted

### Requirement: Resetting needs a session
Resetting a change SHALL need a session: it SHALL NOT be opened to API tokens (spec `api-tokens`, "Endpoints available to tokens") and SHALL NOT be part of the API document, so the MCP server SHALL offer no tool for it.

#### Scenario: Token
- **WHEN** a client holding a read-write API token for TEST resets `export-csv`
- **THEN** the response is HTTP 403, and `export-csv` is unchanged

#### Scenario: MCP tools
- **WHEN** an agent lists the tools of the MCP server
- **THEN** no tool resets a change

#### Scenario: Not a member
- **WHEN** a signed-in user who is not a member of TEST resets `export-csv`
- **THEN** the response is HTTP 404, and `export-csv` is unchanged

### Requirement: Held until the workspace is gone
While the workspace of a reset change is discarding (spec `agent-workspaces`, "Discarding a workspace"), no take SHALL return a request of the change, whichever runner or token makes it. Members SHALL be able to edit its idea, pick its agent and ask for a step meanwhile; the request SHALL wait.

#### Scenario: Step asked for too early
- **WHEN** the workspace of `export-csv` is discarding on "laptop", a member asks for an explore request, and Fish, picked for it, takes a request
- **THEN** Fish does not get the explore request, which stays waiting

#### Scenario: Workspace gone
- **WHEN** "laptop" then confirms that the workspace is discarded, and Fish takes a request
- **THEN** Fish gets the explore request of `export-csv`, whose workspace is `null`

#### Scenario: No workspace
- **WHEN** a member resets `add-tags`, which never had a workspace, and asks for an explore request
- **THEN** the next take of its picked agent returns that request

### Requirement: Agents kept off a held change
While the workspace of a reset change is discarding, an agent's attempt to change that change SHALL be refused with a validation error and SHALL change nothing: importing into it, commenting on it, updating or archiving it, asking for a step, and creating a task in it or moving one into it. A run that is still being stopped thus leaves nothing on the reset change.

#### Scenario: Late import
- **WHEN** a member resets `export-csv` while Fish's run is writing its proposal, and the run imports `export-csv` before the worker stops it
- **THEN** the response is HTTP 422, and `export-csv` stays in Idea with no files and no cards

#### Scenario: Late comment
- **WHEN** Fish comments on `export-csv` while its workspace is discarding
- **THEN** the response is HTTP 422, and the thread stays empty

#### Scenario: Person's comment
- **WHEN** a member comments on `export-csv` while its workspace is discarding
- **THEN** the comment is posted
