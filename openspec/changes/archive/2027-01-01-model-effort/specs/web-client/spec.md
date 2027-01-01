# Spec Delta

## ADDED Requirements

### Requirement: Effort slider
The client SHALL let members choose an effort (spec `change-effort`) with a slider whose positions are Auto, low, medium, high, xhigh and max, in that order. The slider SHALL show the name of the chosen position as text and give it to assistive technology, and SHALL work with the keyboard.

#### Scenario: Keyboard
- **WHEN** a member focuses a slider that is at medium and presses the right arrow key
- **THEN** the slider is at high, and says "high"

#### Scenario: Screen reader
- **WHEN** the slider is at its first position
- **THEN** its value is given to assistive technology as "Auto", not as a number

### Requirement: Effort on the change page
The page of an open change SHALL show the effort slider at the change's effort, and SHALL save a new position once the member has chosen it. When saving fails, the page SHALL say so, and the slider SHALL go back to the saved effort. While the page reloads the change, a slider that is being moved SHALL stay where the member holds it. The page of an archived change SHALL show the effort as text, without a slider.

#### Scenario: Change the effort
- **WHEN** a member moves the slider of `export-csv` from Auto to high and reloads the page
- **THEN** the slider is at high

#### Scenario: Saving fails
- **WHEN** a member moves the slider from Auto to high, and the server cannot be reached
- **THEN** the page shows an error, and the slider is at Auto

#### Scenario: Archived change
- **WHEN** a member opens the page of the archived change `fix-login`, whose effort is high
- **THEN** the page says that its effort is high, and offers no slider

### Requirement: Restart a step from the change page
While an agent works on a step with another effort than the change's, the page SHALL say which effort the step runs with and that the new one applies from the next step. Unless the change is blocked, it SHALL offer "Restart step with this effort", and say that the agent is interrupted and then carries on. After a restart, the note and the button SHALL be gone.

#### Scenario: Moved during a step
- **WHEN** Fish works on the implement request of `export-csv` with medium, and a member moves the slider to max
- **THEN** the page says that the running step keeps medium and that max applies from the next step, and offers "Restart step with this effort"

#### Scenario: Restart
- **WHEN** the member then chooses "Restart step with this effort"
- **THEN** the page still shows Fish working on the implement request, and shows neither the note nor the button

#### Scenario: Moved back
- **WHEN** the member moves the slider back to medium instead
- **THEN** the page shows neither the note nor the button

#### Scenario: No running step
- **WHEN** a member moves the slider of `add-tags`, whose request is waiting
- **THEN** the page shows neither the note nor the button

### Requirement: Effort in the new change dialog
The "New change" dialog (requirement "New change dialog") SHALL offer the effort slider, at Auto each time it opens, and SHALL create the change with the chosen effort. A validation error on the effort SHALL be shown next to the slider.

#### Scenario: With an effort
- **WHEN** a member creates `add-tags` in the dialog with the slider at high
- **THEN** the page of `add-tags` shows the slider at high

#### Scenario: Opened again
- **WHEN** the member then opens the dialog again
- **THEN** its slider is at Auto

## MODIFIED Requirements

### Requirement: Confirm a reset
"Reset to idea" SHALL ask for confirmation in a dialog before anything is sent. The dialog SHALL say that only the name, idea, effort and picked agent stay, that the thread, history, run logs and OpenSpec files are deleted, how many cards are, and that this cannot be undone. With a workspace, it SHALL name the branch deleted with its commits and say that uncommitted files are deleted. When an agent has taken the request, it SHALL say that the agent's work stops.

#### Scenario: What is lost
- **WHEN** a member chooses "Reset to idea" for `export-csv`, which has 4 cards and a workspace, and whose implement request Fish has taken
- **THEN** the dialog says that 4 cards, the branch `export-csv` with its commits and uncommitted files are deleted, that Fish's work stops, and that this cannot be undone

#### Scenario: What stays
- **WHEN** a member chooses "Reset to idea" for `export-csv`
- **THEN** the dialog says that only its name, its idea, its effort and the picked agent stay

#### Scenario: Cancelled
- **WHEN** the member cancels the dialog
- **THEN** the dialog closes, and nothing is sent or changed

#### Scenario: Reset fails
- **WHEN** the member confirms, and the server refuses or cannot be reached
- **THEN** the page shows the error, and the dialog stays open

#### Scenario: Another change while the dialog is open
- **WHEN** the dialog is open, and the member goes back in the browser's history to the page of `add-labels`
- **THEN** the page of `add-labels` is shown with no dialog open, and nothing is reset
