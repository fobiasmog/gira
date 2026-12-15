## ADDED Requirements

### Requirement: Agent at work on the changes screen
On the changes screen, an open change's header SHALL show a spinner next to the change's name while an agent works on it: the agent has taken its open request, of any kind, the change is not blocked, and the agent is online (spec `change-requests`, "Check-ins"). The spinner SHALL have an accessible name, also its tooltip, that names the agent and the step. It SHALL not turn when the viewer's system asks for reduced motion.

#### Scenario: Agent implementing
- **WHEN** Fish, who is online, has taken the implement request of `export-csv`, and a member opens the changes screen
- **THEN** the header of `export-csv` shows the spinner, named "Fish is working: implementing", and the other changes show none

#### Scenario: Request still waiting
- **WHEN** the explore request of `export-csv` is waiting for an agent
- **THEN** its header shows no spinner

#### Scenario: Agent on the change without a request
- **WHEN** Fish finished the explore request of `export-csv` with questions and is still on the change
- **THEN** its header shows the waiting marker and no spinner

#### Scenario: Blocked change
- **WHEN** Fish's context filled up while it was implementing `export-csv`
- **THEN** its header shows the waiting marker and no spinner

#### Scenario: Worker stopped
- **WHEN** Fish has taken the implement request of `export-csv`, and its last check-in was 10 minutes ago
- **THEN** its header shows no spinner

#### Scenario: Reduced motion
- **WHEN** a member whose system asks for reduced motion opens the changes screen while Fish is implementing `export-csv`
- **THEN** the header of `export-csv` shows the marker with the same name, and it does not turn

### Requirement: Changes screen kept up to date
While the changes screen is open and the page is visible, the client SHALL reload the open changes and the agents' states at least every 15 seconds and show what changed without reloading the page. It SHALL load a change's listed tasks again when its task counts changed. Sections and groups SHALL stay open or closed as they were. A reload that fails SHALL show no error and leave the screen as it is, and the next one SHALL try again.

#### Scenario: Agent starts and finishes
- **WHEN** a member has the changes screen open with the explore request of `export-csv` waiting, and Fish takes the request and later finishes it with questions
- **THEN** without reloading, the header of `export-csv` shows the spinner, and later the waiting marker and no spinner

#### Scenario: Change moves to another group
- **WHEN** a member closed the section of `export-csv` in Proposed, and Fish takes its implement request
- **THEN** without reloading, `export-csv` is listed in the Implementing group with the spinner, and its section is still closed

#### Scenario: Card finished
- **WHEN** the section of `export-csv` is open, and Fish moves its card TEST-9 to the done column
- **THEN** without reloading, the counts of `export-csv` include TEST-9 as done, and TEST-9 is marked as done in the list

#### Scenario: Archived by its agent
- **WHEN** Fish finishes the archive request of `old-work`, which archives the change
- **THEN** without reloading, `old-work` leaves the open changes and is listed under the archived changes

#### Scenario: Failed reload
- **WHEN** one reload fails because the server cannot be reached, and the next one succeeds
- **THEN** the screen keeps what it showed with no error message, and then shows what changed
