## ADDED Requirements

### Requirement: Toast notifications
The client SHALL show short messages about the outcome of an action as toasts in the bottom-right corner of the window, above any open dialog, with the newest at the bottom. In every supported browser, each toast SHALL be only as tall as its message, and the rest of the window SHALL stay visible and clickable. A toast SHALL close after five seconds or with its close button, and SHALL be announced through a polite live region.

#### Scenario: Toast in Safari
- **WHEN** a member saves something in the latest Safari and the client shows "Changes saved"
- **THEN** the toast appears in the bottom-right corner, only as tall as its message, and the rest of the window is unchanged

#### Scenario: Several toasts
- **WHEN** two actions in a row each show a toast
- **THEN** both toasts are stacked upward from the bottom-right corner, the newest at the bottom, and each is only as tall as its own message

#### Scenario: Page behind the toasts
- **WHEN** a toast is shown
- **THEN** a control above the toast, in the same corner of the window, can still be clicked

#### Scenario: Closing a toast
- **WHEN** a member clicks a toast's close button, or five seconds pass
- **THEN** the toast disappears and the other toasts keep their place at the bottom edge
