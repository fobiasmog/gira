# Spec Delta

## MODIFIED Requirements

### Requirement: Archive and view archived tasks
Members SHALL be able to archive a task. Archived tasks SHALL disappear from boards, change task lists, statistics and subtask lists, and SHALL appear in the API's list of the project's archived tasks, newest first. The API SHALL return an archived task to members, read-only, with its description, comments, subtasks, creator and assignee. The web client shows no archived tasks (spec `web-client`, "No screens for archived tasks").

#### Scenario: Archive a task
- **WHEN** a member archives task GOAL-5
- **THEN** GOAL-5 is no longer on the board and is first in the API's list of the project's archived tasks

#### Scenario: Edit an archived task
- **WHEN** a client tries to update an archived task
- **THEN** the request is rejected and the task is unchanged

#### Scenario: Read an archived task
- **WHEN** a client requests the archived task GOAL-5 by its key
- **THEN** the response holds its fields, with the time it was archived
