# Spec Delta

## ADDED Requirements

### Requirement: Confirmations on the change page
A confirmation dialog on the change page (requirements "Archiving a change" and "Change page") SHALL open only when the member chooses the action it confirms. It SHALL close once the change is archived, and when the page goes on to show another change, and SHALL NOT open again by itself.

#### Scenario: Archived once confirmed
- **WHEN** a member chooses "Archive only" on the page of `fix-login` and confirms
- **THEN** the dialog closes, the page shows `fix-login` as archived, and no dialog is open

#### Scenario: Archiving cancelled
- **WHEN** a member chooses "Archive only" on the page of `fix-login` and cancels the dialog
- **THEN** the dialog closes and does not open again, and `fix-login` stays open

#### Scenario: Another change while the archive dialog is open
- **WHEN** a member opens the page of `add-labels` and then that of `fix-login`, chooses "Archive only" there, and goes back in the browser's history to `add-labels` without answering
- **THEN** the page of `add-labels` is shown with no dialog open, and both changes stay open

#### Scenario: Another change while the restart confirmation is open
- **WHEN** a member opens the page of `add-labels` and then that of `export-csv`, which is in Exploring, saves an edited idea there, and goes back in the browser's history to `add-labels` without answering the confirmation
- **THEN** the page of `add-labels` is shown with no dialog open, and the ideas of both changes are unchanged

### Requirement: Change page after archiving
Once a member has archived a change from its page, the page SHALL show it as the page of an archived change (requirement "Change page") without being reloaded, whether the page was opened by the change's name or by its id.

#### Scenario: Opened by its id
- **WHEN** a member opens the page of `fix-login` by its id, chooses "Archive only" and confirms
- **THEN** the page says when `fix-login` was archived, and offers no "Archive only" action and no comment field

#### Scenario: Open request when archiving
- **WHEN** `fix-login` has an open explore request, and a member who opened its page by its id archives it there
- **THEN** the thread shows that the member cancelled the request, and the page offers no request or agent actions

#### Scenario: Idea being edited when archiving
- **WHEN** a member who opened the page of `fix-login` by its id is editing its idea, and archives it without saving
- **THEN** the page shows the idea as it was last saved, with no field to edit it
