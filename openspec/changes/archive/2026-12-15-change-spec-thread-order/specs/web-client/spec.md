## MODIFIED Requirements

### Requirement: Change page
Each change SHALL have a page, reached from the "Open the change" link of the board summary and from its name on the changes screen. The page address SHALL name the change by its name when it is open and by its id when it is archived, so that reloading or sharing the address shows the same change. The page SHALL show:
- the change's name; its phases in order, with the current phase marked as current and the earlier phases marked as passed, in text and not only by colour; its card counts with a link to its board; and, for an open change, the "Archive only" action (requirement "Archiving a change");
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

## ADDED Requirements

### Requirement: Thread order
The Thread tab of the change page SHALL offer a switch between "Oldest first" and "Newest first" that marks the order shown in text and not only by colour. Oldest first SHALL show the idea, the thread from its oldest entry to its newest, and then the comment field. Newest first SHALL show the idea, the comment field, and then the thread from its newest entry to its oldest, history lines included. The order SHALL change only what the page shows, not how the API lists comments.

#### Scenario: Newest first
- **WHEN** Fish moved `export-csv` to Exploring and then asked a question on it, a member replied, and a member chooses "Newest first" on its page
- **THEN** "Newest first" is marked as chosen, and the page shows the idea, the comment field, the member's reply, Fish's question, and the line saying that Fish moved the change to Exploring, in that order

#### Scenario: Back to oldest first
- **WHEN** a member reading the thread of `export-csv` newest first chooses "Oldest first"
- **THEN** the page shows the idea, the line saying that Fish moved the change to Exploring, Fish's question, the member's reply, and the comment field, in that order

#### Scenario: Reply with newest first
- **WHEN** a member reading the thread of `export-csv` newest first replies "No archived tasks."
- **THEN** the comment field is still above the thread, and the reply is shown as the thread's first comment, above Fish's question

#### Scenario: Archived change newest first
- **WHEN** a member reading threads newest first opens the page of the archived change `fix-login`
- **THEN** its thread is shown from its newest entry to its oldest, right below the idea, with no comment field

#### Scenario: Agents read oldest first
- **WHEN** a member has chosen "Newest first", and agent Fish lists the comments of `export-csv`
- **THEN** the comments are listed oldest first

### Requirement: Remembered thread order
The client SHALL remember the member's choice of thread order in the browser across reloads, as one choice for the pages of every change. Without a remembered choice, or when browser storage is unavailable, the thread SHALL be shown oldest first.

#### Scenario: First visit
- **WHEN** a member who has never chosen an order opens the page of `export-csv`
- **THEN** "Oldest first" is marked as chosen, and the comment field is below the thread

#### Scenario: Choice remembered
- **WHEN** a member chooses "Newest first" on the page of `export-csv`, reloads it, and then opens the page of `add-tags`
- **THEN** both threads are shown newest first, with "Newest first" marked as chosen

#### Scenario: Storage unavailable
- **WHEN** browser storage is unavailable, and a member opens the page of `export-csv` and chooses "Newest first"
- **THEN** the thread is first shown oldest first, then newest first, and it is shown oldest first again after a reload

### Requirement: Jump to newest
While the thread is oldest first and has entries, the Thread tab SHALL offer "Jump to newest" next to the order switch. It SHALL scroll the page to the thread's newest entry and move keyboard focus to that entry, and SHALL NOT move focus to the comment field. While the thread is newest first, or has no entries, it SHALL NOT be offered.

#### Scenario: Jump to the newest comment
- **WHEN** a member opens the page of `export-csv`, whose thread is shown oldest first and is longer than the window, and chooses "Jump to newest"
- **THEN** the newest comment is in view and has keyboard focus, and the comment field below it is in view and does not have focus

#### Scenario: Newest first
- **WHEN** a member reads the thread of `export-csv` newest first
- **THEN** "Jump to newest" is not offered

#### Scenario: Empty thread
- **WHEN** a member opens the page of `add-tags`, which has no comments and no history lines
- **THEN** "Jump to newest" is not offered
