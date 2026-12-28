## MODIFIED Requirements

### Requirement: API tokens screen
The settings SHALL include an API tokens screen that lists the user's tokens and creates one from a name, read-only or read-write access, an expiry of 7, 30, 90 or 365 days, and the current password, saying that a token reaches all the user's projects. A new token's value SHALL be shown once, with a copy control and a warning that it will not be shown again. Revoking SHALL ask for confirmation. The screen SHALL link to the API documentation.

#### Scenario: Create and copy
- **WHEN** a user creates a token on the API tokens screen with their correct password
- **THEN** the token's value is shown with a copy control and a warning that it will not be shown again, and the token appears in the list

#### Scenario: No project
- **WHEN** a user member of GOAL and TEST opens the API tokens screen
- **THEN** the creation form has no project field, the list shows no project for any token, and the screen says that a token reaches all of the user's projects

#### Scenario: Value not shown again
- **WHEN** a user leaves the API tokens screen after creating a token and comes back
- **THEN** the list shows the token without its value

#### Scenario: Wrong password
- **WHEN** a user submits the creation form with a wrong current password
- **THEN** the error is shown under the password field and the other fields keep their values

#### Scenario: Revoke
- **WHEN** a user chooses to revoke a token and confirms
- **THEN** the token disappears from the list

#### Scenario: Password change warning
- **WHEN** a user opens the password change form
- **THEN** it states that changing the password revokes all API tokens and disconnects all connected apps

#### Scenario: Link to the API documentation
- **WHEN** a user follows the API documentation link on the API tokens screen
- **THEN** the API documentation page opens
