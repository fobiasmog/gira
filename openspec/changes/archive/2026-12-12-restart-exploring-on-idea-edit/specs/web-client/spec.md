## MODIFIED Requirements

### Requirement: Change page
Each change SHALL have a page, reached from the "Open the change" link of the board summary and from its name on the changes screen. The page address SHALL name the change by its name when it is open and by its id when it is archived, so that reloading or sharing the address shows the same change. The page SHALL show:
- the change's name; its phases in order, with the current phase marked as current and the earlier phases marked as passed, in text and not only by colour; its card counts with a link to its board; and, for an open change, the "Archive only" action (requirement "Archiving a change");
- below them, and below the change's request and workspace (requirements "Requests on the change page" and "Workspace on the change page"), one panel the width of the page with three tabs: Thread, OpenSpec and Log.

The Thread tab SHALL show:
- the change's idea, formatted, with an edit action while the change is in Idea or Exploring;
- its thread, oldest first: each comment with its author, marked as an agent where it is one (requirement "Agent marker"), and each entry of its history as a line among the comments at its time, naming who moved the change to which phase, who imported which files, or who edited the idea and restarted exploring; and, for an open change, a field to add a comment.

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
- **WHEN** agent Fish's question is the newest comment on `export-csv`, and a member replies "No archived tasks." on its page
- **THEN** the reply is shown last in the thread, and `export-csv` is no longer marked as waiting for people

#### Scenario: History in the thread
- **WHEN** Fish moved `export-csv` to Exploring and then asked a question on it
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
