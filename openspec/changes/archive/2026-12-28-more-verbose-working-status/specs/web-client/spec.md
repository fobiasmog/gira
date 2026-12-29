## ADDED Requirements

### Requirement: Steps on the change page
The change page SHALL show the steps Idea, Exploring, Proposed, Implementing, Done and Archived, in that order. One step SHALL be marked as current: the change's phase, or Archived once the change is archived. Each step before the current one that the change reached SHALL be marked as passed; a step it skipped SHALL be marked as neither. The marks SHALL be given in text and not only by colour.

#### Scenario: Open change
- **WHEN** a member opens the page of `export-csv`, which is in Exploring
- **THEN** Idea is marked as passed, Exploring as current, and Proposed, Implementing, Done and Archived as neither

#### Scenario: Archived change
- **WHEN** a member opens the page of `fix-login`, which was archived in Done
- **THEN** Idea, Exploring, Proposed, Implementing and Done are marked as passed, and Archived as current

#### Scenario: Archived before it was done
- **WHEN** a member opens the page of `old-idea`, which was archived in Proposed
- **THEN** Idea, Exploring and Proposed are marked as passed, Implementing and Done as neither, and Archived as current

#### Scenario: Archived from the page
- **WHEN** a member archives `fix-login`, which is in Done, from its page
- **THEN** without reloading the page, Done is marked as passed and Archived as current

### Requirement: Steps under way on the change page
While an agent works on an open change (requirement "Agent at work on the changes screen"), the current step SHALL carry a spinner whose accessible name and tooltip say what the changes screen's spinner says. While it writes the proposal of a change in Idea or Exploring, Proposed SHALL be current and read "Proposing". While it archives a change, Archived SHALL be current and read "Archiving". The change's phase SHALL then be marked as passed.

#### Scenario: Writing the proposal
- **WHEN** Fish, who is online, has taken the propose request of `export-csv`, which is in Exploring, and a member opens its page
- **THEN** Idea and Exploring are marked as passed, and the current step reads "Proposing" and carries the spinner, named "Fish is working: writing the proposal"

#### Scenario: Proposal written
- **WHEN** a member has the page of `export-csv` open while Fish writes its proposal, and Fish imports it and finishes the request
- **THEN** within 10 seconds, without reloading the page, Proposed is current and reads "Proposed", and no step carries the spinner

#### Scenario: Archiving
- **WHEN** Fish, who is online, has taken the archive request of `fix-login`, which is in Done, and a member opens its page
- **THEN** Idea to Done are marked as passed, and the current step reads "Archiving" and carries the spinner, named "Fish is working: archiving and syncing specs"

#### Scenario: Archiving before it was done
- **WHEN** Fish, who is online, has taken the archive request of `old-idea`, which is in Proposed
- **THEN** Idea, Exploring and Proposed are marked as passed, Implementing and Done as neither, and the current step reads "Archiving" and carries the spinner

#### Scenario: Implementing
- **WHEN** Fish, who is online, has taken the implement request of `export-csv`
- **THEN** Implementing is current, reads "Implementing" and carries the spinner, named "Fish is working: implementing"

#### Scenario: Replying
- **WHEN** Fish, who is online, has taken the reply request of `export-csv`, which is in Proposed
- **THEN** Proposed is current, reads "Proposed" and carries the spinner, named "Fish is working: replying"

#### Scenario: Request still waiting
- **WHEN** the propose request of `export-csv`, which is in Exploring, is waiting for an agent
- **THEN** Exploring is current, no step reads "Proposing", and no step carries the spinner

#### Scenario: Worker stopped
- **WHEN** Fish has taken the archive request of `fix-login`, which is in Done, and its last check-in was 10 minutes ago
- **THEN** Done is current, no step reads "Archiving", and no step carries the spinner

#### Scenario: Blocked change
- **WHEN** Fish's context filled up while it was writing the proposal of `export-csv`
- **THEN** Exploring is current, and no step carries the spinner

#### Scenario: Reduced motion
- **WHEN** a member whose system asks for reduced motion opens the page of `export-csv` while Fish implements it
- **THEN** Implementing carries the spinner with the same name, and it does not turn

### Requirement: Steps under way on the board tabs
While an agent works on an open change (requirement "Agent at work on the changes screen"), the change's board tab SHALL show a spinner beside its phase, named as on the changes screen. While the agent writes the proposal of a change in Idea or Exploring, or archives a change, the tab SHALL show "Proposing" or "Archiving" in place of the phase (requirement "Steps under way on the change page").

#### Scenario: Step under way
- **WHEN** Fish, who is online, has taken the propose request of `export-csv`, which is in Exploring, and nobody works on `add-labels`, which is in Implementing
- **THEN** the tab `export-csv` shows "Proposing" and the spinner, named "Fish is working: writing the proposal", and the tab `add-labels` shows Implementing and no spinner

#### Scenario: Agent at work
- **WHEN** Fish, who is online, has taken the implement request of `add-labels`
- **THEN** the tab `add-labels` shows Implementing and the spinner, named "Fish is working: implementing"

#### Scenario: Archiving
- **WHEN** Fish, who is online, has taken the archive request of `fix-login`, which is in Done
- **THEN** the tab `fix-login` shows "Archiving" and the spinner

#### Scenario: Request still waiting
- **WHEN** the propose request of `export-csv`, which is in Exploring, is waiting for an agent
- **THEN** the tab `export-csv` shows Exploring and no spinner

### Requirement: Board tabs kept up to date
While the board is shown and the page is visible, the client SHALL reload the project's open changes and its agents every 10 seconds. Each tab SHALL then follow its change's phase, its step under way, its spinner and its waiting marker. The row SHALL keep the same tabs: a change created or archived meanwhile SHALL be added to or taken from the row when the board is loaded again.

#### Scenario: Proposal written
- **WHEN** a member has the board of `export-csv` open while Fish writes its proposal, and Fish imports it and finishes the request
- **THEN** within 10 seconds, without reloading the page, the tab `export-csv` shows Proposed and no spinner

#### Scenario: Question asked
- **WHEN** a member has the board of `add-labels` open, and Fish finishes the explore request of `export-csv` with questions
- **THEN** within 10 seconds, the tab `export-csv` shows the waiting marker and no spinner

#### Scenario: Change created elsewhere
- **WHEN** a member has the board of `add-labels` open, and another member creates `fix-login`
- **THEN** the row of tabs stays as it was, and shows `fix-login` once the board is loaded again

## MODIFIED Requirements

### Requirement: Change page
Each change SHALL have a page, reached from the "Open the change" link of the board summary and from its name on the changes screen. The page address SHALL name the change by its name when it is open and by its id when it is archived, so that reloading or sharing the address shows the same change. The page SHALL show:
- the change's name; its steps in order (requirement "Steps on the change page"); its card counts with a link to its board; and, for an open change, the "Archive only" action (requirement "Archiving a change");
- below them, and below the change's request and workspace (requirements "Requests on the change page" and "Workspace on the change page"), one panel the width of the page with three tabs: Thread, OpenSpec and Log.

The Thread tab SHALL show:
- the change's idea, formatted, with an edit action while the change is in Idea or Exploring;
- its thread, in the order the member chose, oldest first unless they chose newest first (requirement "Thread order"): each comment with its author, marked as an agent where it is one (requirement "Agent marker"), and each entry of its history as a line among the comments at its time, naming who moved the change to which phase, who imported which files, or who edited the idea and restarted exploring; and, for an open change, a field to add a comment.

While the change is in Exploring, saving an edited idea SHALL first ask the member to confirm that exploring starts over (spec `change-requests`, "Restart exploring"). While an agent has taken the change's request, the confirmation SHALL name the agent and say that its work stops. Cancelling the confirmation SHALL keep the edited text in the field and change nothing. Saving an idea that is unchanged SHALL ask for no confirmation.

The OpenSpec tab SHALL show the change's files: a tab for each file and one for `tasks.md` with the change's marked text, each shown formatted, with a switch that shows the file's text exactly as imported; and who imported the change last, and when.

The Log tab SHALL show the output of the change's requests (requirement "Log tab").

The page SHALL open on the Thread tab. The page address SHALL name the tab shown, other than Thread, so that reloading or sharing the address shows the same tab, and choosing a tab SHALL change the address without adding to the browser's history. As in any tab list, the arrow keys SHALL move between the tabs. Text typed into the comment field SHALL be kept while another tab is shown, so that the button for the next step (requirement "Requests on the change page") sends it from any tab.

The page SHALL offer no menu to choose a phase: a change's phase moves with the steps its agent takes (spec `change-requests`) and through the API. An archived change's page SHALL offer no idea editing, no comment field and no "Archive only" action. An address that names no change of the project SHALL show a message that the change is archived or does not exist.

#### Scenario: Review a proposal
- **WHEN** a member opens the page of `export-csv`, which is in Proposed and whose last import brought a proposal, a design, the spec `export` and a tasks text, and chooses the OpenSpec tab
- **THEN** the page marks Idea and Exploring as passed and Proposed as current, offers the tabs `proposal.md`, `design.md`, `specs/export/spec.md` and `tasks.md`, and shows the proposal formatted

#### Scenario: Thread first
- **WHEN** a member opens the page of `export-csv` from the changes screen
- **THEN** the Thread tab is shown, with the idea and the thread across the width of the page

#### Scenario: Tab in the address
- **WHEN** a member shows the OpenSpec tab of `export-csv` and reloads the page
- **THEN** the OpenSpec tab is shown again

#### Scenario: Comment kept across tabs
- **WHEN** a member types "Start with the API." into the comment field of `export-csv`, which is in Proposed, shows the OpenSpec tab, and chooses "Implement"
- **THEN** the comment goes with the implement request, and the comment field is empty when the Thread tab is shown again

#### Scenario: Answer in the thread
- **WHEN** agent Fish's question is the newest comment on `export-csv`, and a member who reads its thread oldest first replies "No archived tasks." on its page
- **THEN** the reply is shown last in the thread, and `export-csv` is no longer marked as waiting for people

#### Scenario: History in the thread
- **WHEN** Fish moved `export-csv` to Exploring and then asked a question on it, and a member reads its thread oldest first
- **THEN** the thread shows a line saying that Fish moved the change to Exploring, above Fish's question

#### Scenario: Source of a file
- **WHEN** a member shows `design.md` of `export-csv`, which holds a table, and switches to its source
- **THEN** the text of `design.md` is shown exactly as imported, the table's lines included

#### Scenario: Phase menu
- **WHEN** a member opens the page of `export-csv`, which is open and in Proposed
- **THEN** the page marks Proposed as current, and offers no menu to choose a phase

#### Scenario: Edit the idea while exploring
- **WHEN** Fish is working on the explore request of `export-csv`, and a member edits its idea, saves it and confirms
- **THEN** the page shows the new idea, a thread line saying that the member edited the idea and restarted exploring, and the explore request as waiting for Fish

#### Scenario: Confirmation names the agent
- **WHEN** Fish is working on the explore request of `export-csv`, and a member edits its idea and saves it
- **THEN** the page asks the member to confirm, saying that Fish's work stops and exploring starts over

#### Scenario: Restart not confirmed
- **WHEN** a member edits the idea of `export-csv`, which is in Exploring, saves it, and cancels the confirmation
- **THEN** the edited text is still in the field, and the idea, the request and the thread of `export-csv` are unchanged

#### Scenario: Idea fixed
- **WHEN** a member opens the page of `export-csv` while it is in Proposed
- **THEN** its idea is shown without an edit action

#### Scenario: Archived change
- **WHEN** a member opens the page of the archived change `fix-login`
- **THEN** its idea, thread, files and log are shown, with no idea editing, comment field or "Archive only" action

#### Scenario: Unknown change
- **WHEN** a member opens a page address naming the change `no-such-change`
- **THEN** the page says that the change is archived or does not exist
