## MODIFIED Requirements

### Requirement: Create a project
The system SHALL let a signed-in user create a project with a title of 1 to 100 characters and a short name of 2 to 10 characters consisting of uppercase Latin letters and digits, starting with a letter. A user SHALL also be able to do so with a read-write personal API token sent straight to the API (spec `api-tokens`, "Endpoints for personal tokens only"). The creator SHALL become the project's owner and first member, and the project SHALL start with the default board columns.

#### Scenario: Valid project
- **WHEN** a user creates a project titled "Goalner" with short name "GOAL"
- **THEN** the project exists, the user is its owner and only member, and its board has the columns "To Do", "Work" and "Done"

#### Scenario: Invalid short name
- **WHEN** a user submits the short name "goal-1"
- **THEN** creation is rejected with a validation error on the short name

#### Scenario: With a personal token
- **WHEN** Alice creates a project titled "mynewthing" with short name "MNT" through the API with her read-write personal token
- **THEN** the project exists with Alice as its owner and only member and the default columns, exactly as if she had created it in the app
