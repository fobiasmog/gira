# Spec Delta

## ADDED Requirements

### Requirement: Keyboard shortcut to post a comment
While the comment field of the task page or of the change page has keyboard focus, pressing Cmd+Enter or Ctrl+Enter SHALL post the comment as the "Post comment" button does, attached files included, on every platform. While that button is disabled, the shortcut SHALL do nothing. Enter alone SHALL still add a line break. The hint of the comment field SHALL name the shortcut. On the change page the shortcut SHALL post the comment only, and SHALL NOT ask for a step.

#### Scenario: Post with Ctrl+Enter on a task
- **WHEN** a member types "Looks good" into the comment field of a task and presses Ctrl+Enter
- **THEN** the comment "Looks good" is shown among the task's comments, and the comment field is empty

#### Scenario: Post with Cmd+Enter on a change
- **WHEN** a member types "No archived tasks." into the comment field of `export-csv`, which is in Proposed, and presses Cmd+Enter
- **THEN** the comment is shown in the thread, the comment field is empty, and no implement request was asked for

#### Scenario: Attached files go with the comment
- **WHEN** a member types "See the plan", attaches `plan.txt` and presses Ctrl+Enter
- **THEN** the comment is posted with `plan.txt` attached

#### Scenario: Empty comment field
- **WHEN** a member presses Ctrl+Enter in a comment field that holds only spaces
- **THEN** no comment is posted

#### Scenario: Enter alone
- **WHEN** a member types "First", presses Enter and types "Second"
- **THEN** the comment field holds two lines, and no comment is posted

#### Scenario: Pressed twice
- **WHEN** a member types "Looks good" and presses Ctrl+Enter twice before the first answer has come
- **THEN** one comment "Looks good" is posted

#### Scenario: Shortcut named in the hint
- **WHEN** a member opens a task
- **THEN** the hint under the comment field says that Ctrl+Enter or Cmd+Enter posts the comment

### Requirement: Keyboard shortcut to save an edited comment
While the text field of a comment that is being edited has keyboard focus, on the task page or on the change page, pressing Cmd+Enter or Ctrl+Enter SHALL save the comment as its "Save" button does. While the text is blank or a save is under way, the shortcut SHALL do nothing. Enter alone SHALL still add a line break.

#### Scenario: Save an edit with Ctrl+Enter
- **WHEN** a member edits their comment on a task, replaces its text with "Updated plan" and presses Ctrl+Enter
- **THEN** the comment shows "Updated plan", marked as edited, and is no longer being edited

#### Scenario: Save an edit with Cmd+Enter on a change
- **WHEN** a member edits their comment on `export-csv`, replaces its text with "No archived tasks, please." and presses Cmd+Enter
- **THEN** the thread shows the comment with the new text

#### Scenario: Blank edit
- **WHEN** a member edits their comment "See the plan", clears its text and presses Ctrl+Enter
- **THEN** the comment is still being edited, and it still reads "See the plan" once the member cancels
