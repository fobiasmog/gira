## RENAMED Requirements

- FROM: `### Requirement: Token reach is limited to its project`
- TO: `### Requirement: Token reach`

## MODIFIED Requirements

### Requirement: Create a personal API token
A signed-in user SHALL be able to create an API token with a name of 1 to 100 characters, an access level of read-only or read-write, and an expiry of 1 to 365 days from creation. A token SHALL NOT be created for a project: it reaches the projects that requirement "Token reach" gives it. The response SHALL contain the token's value, which SHALL NOT be retrievable afterwards. A user SHALL have at most 20 unexpired personal tokens. Connection tokens SHALL NOT count toward this limit.

#### Scenario: Successful creation
- **WHEN** a user creates a read-write token named "CI" expiring in 90 days, entering their correct password
- **THEN** the response contains the token's value, name, access level and expiry, and no project, and the token is listed among the user's tokens

#### Scenario: Project the user does not belong to
- **WHEN** a user's creation request also names a project, such as one they are not a member of
- **THEN** the token is created as without it, and reaches only the projects of requirement "Token reach"

#### Scenario: Expiry over a year
- **WHEN** a user requests a token expiring in 366 days
- **THEN** creation is rejected with a validation error on the expiry and no token is created

#### Scenario: No expiry
- **WHEN** a user requests a token without an expiry
- **THEN** creation is rejected with a validation error on the expiry and no token is created

#### Scenario: Token limit
- **WHEN** a user with 20 unexpired tokens requests another one
- **THEN** creation is rejected with a validation error and no token is created

### Requirement: List and revoke tokens
A user SHALL be able to list their unexpired personal tokens, each with its name, access level, the last four characters of its value, expiry, creation time and last use, and SHALL be able to revoke any of them without re-entering the password. A revoked token SHALL stop authenticating immediately. A user SHALL NOT be able to see or revoke another user's tokens. Connection tokens SHALL NOT be listed and SHALL NOT be revocable here; they end with their connection.

#### Scenario: Listing does not reveal values
- **WHEN** a user lists their tokens
- **THEN** each entry shows the last four characters of the token's value and never the whole value

#### Scenario: Revoke
- **WHEN** a user revokes their token "CI"
- **THEN** the next request made with that token receives HTTP 401

#### Scenario: Another user's token
- **WHEN** a user requests revocation of a token id that belongs to another user
- **THEN** the response is HTTP 404 and the token keeps working

#### Scenario: Connection token id
- **WHEN** a user requests revocation of the id of one of their connection tokens
- **THEN** the response is HTTP 404 and the connection keeps working

### Requirement: Token reach
A personal token and a connection token SHALL reach every non-archived project their owner is a member of at the time of each request. Requests for any other project SHALL receive HTTP 404, as for a non-member. With such a token, the project list SHALL contain exactly the projects it reaches. Personal tokens created when tokens were made for one project SHALL reach the same projects as every other personal token.

#### Scenario: Another project of the owner
- **WHEN** Alice, a member of GOAL and TEST, requests the tasks of TEST with her personal token
- **THEN** TEST's tasks are returned

#### Scenario: Project list
- **WHEN** Alice, a member of GOAL and TEST and of the archived project OLD, requests the project list with her personal token
- **THEN** the list contains GOAL and TEST

#### Scenario: Project of others
- **WHEN** Alice's personal token requests the tasks of OPS, a project she is not a member of
- **THEN** the response is HTTP 404

#### Scenario: Comment in another project
- **WHEN** Alice's personal token edits a comment of hers on a task of OPS, a project she has left
- **THEN** the response is HTTP 404 and the comment is unchanged

#### Scenario: Project joined later
- **WHEN** Alice accepts an invitation to OPS and then lists her projects with a personal token created before
- **THEN** the list contains OPS

#### Scenario: Token made for one project
- **WHEN** Alice, a member of GOAL and TEST, lists her projects with a token that was created for GOAL alone before tokens reached all projects
- **THEN** the list contains GOAL and TEST

#### Scenario: Connection token project list
- **WHEN** a connection token owned by a member of GOAL and TEST, and of the archived project OLD, requests the project list
- **THEN** the list contains GOAL and TEST

#### Scenario: Connection token after leaving
- **WHEN** the owner of a connection token leaves TEST and the token then requests TEST's tasks
- **THEN** the response is HTTP 404, and requests for the owner's other projects keep working

### Requirement: Endpoints available to tokens
Tokens SHALL be accepted only by endpoints explicitly opened to them: reading the project, its board, its columns and its member list; tasks and their subtasks, placement, completion, label, change and comments; editing and deleting comments; labels; changes, their comments and their files (spec `changes`, spec `comments` and spec `openspec-changes`); requests, releasing a change's agent and reporting a full context (spec `change-requests`); importing OpenSpec changes (spec `openspec-changes`); reading one's own profile; and file downloads. Every other endpoint SHALL answer a token with HTTP 403 and have no effect, including endpoints added later unless they are opened.

#### Scenario: Project administration
- **WHEN** a read-write token of the owner of GOAL renames or archives GOAL, invites someone, removes a member, or adds, renames, moves or deletes a column, or a member's read-write token leaves GOAL
- **THEN** each request receives HTTP 403 and nothing changes

#### Scenario: Account management
- **WHEN** a read-write token changes its owner's profile, password or avatar, or lists, creates or revokes tokens
- **THEN** each request receives HTTP 403 and nothing changes

#### Scenario: Data across projects
- **WHEN** a token requests teammates, statistics or announcements
- **THEN** each request receives HTTP 403

#### Scenario: Member list
- **WHEN** a read-only token for GOAL requests GOAL's members
- **THEN** the members are returned

#### Scenario: Column list
- **WHEN** a read-only token for GOAL requests GOAL's columns
- **THEN** the columns are returned in board order

#### Scenario: Columns of another project
- **WHEN** a token requests the columns of OPS, a project its owner does not belong to
- **THEN** the response is HTTP 404

#### Scenario: Own profile
- **WHEN** a token requests the signed-in user's profile
- **THEN** its owner's profile is returned

#### Scenario: OpenSpec import
- **WHEN** a read-write token for GOAL imports an OpenSpec change into GOAL, and a read-only token for GOAL opens it
- **THEN** both requests succeed

#### Scenario: OpenSpec import with a read-only token
- **WHEN** a read-only token for GOAL imports an OpenSpec change
- **THEN** the response is HTTP 403 with the code `insufficient_scope` and nothing changes

#### Scenario: Changes
- **WHEN** a read-write token for GOAL creates a change, puts a task into it, lists the changes and archives the change
- **THEN** each request succeeds

#### Scenario: Changes with a read-only token
- **WHEN** a read-only token for GOAL lists GOAL's changes and then tries to create one
- **THEN** the list is returned, and the creation receives HTTP 403 with the code `insufficient_scope` and creates nothing

#### Scenario: Change thread, phase and files
- **WHEN** a read-write token for GOAL moves a change to Exploring and comments on it, and a read-only token for GOAL lists the change's comments and reads its `proposal.md`
- **THEN** each request succeeds

#### Scenario: Change thread with a read-only token
- **WHEN** a read-only token for GOAL comments on a change or moves it to another phase
- **THEN** each request receives HTTP 403 with the code `insufficient_scope` and nothing changes

#### Scenario: Requests
- **WHEN** a read-write token for GOAL asks for an explore request on a change, an agent's read-write token for GOAL takes it and finishes it, and the first token releases the agent
- **THEN** each request succeeds

#### Scenario: Requests with a read-only token
- **WHEN** a read-only token for GOAL asks for a request, takes one, finishes one, cancels one, releases a change's agent or reports a full context
- **THEN** each request receives HTTP 403 with the code `insufficient_scope` and nothing changes

### Requirement: File downloads with a token
A token SHALL be able to download the attachments of comments in the projects it reaches and the avatars of those projects' members, including its owner's. Any other file SHALL receive HTTP 404, as for a user who may not see it.

#### Scenario: Attachment in the token's project
- **WHEN** a token of a member of GOAL downloads an attachment of a comment on a GOAL task
- **THEN** the file is returned

#### Scenario: Attachment in another project
- **WHEN** a personal token downloads an attachment of a comment in OPS, a project its owner does not belong to
- **THEN** the response is HTTP 404

### Requirement: Token lifetime and revocation
A token SHALL stop authenticating when:
- it expires;
- its owner revokes it (personal tokens) or its connection ends (connection tokens);
- the owner's password is changed or reset.

Leaving a project, being removed from it, or its archiving SHALL NOT end a token: the token SHALL stop reaching that project (requirement "Token reach"). A token that stopped authenticating SHALL NOT work again. The time of a token's last use SHALL be recorded to within one hour.

#### Scenario: Password changed
- **WHEN** a user with two tokens changes their password from settings
- **THEN** requests with either token receive HTTP 401, and the user's current session stays signed in

#### Scenario: Password reset
- **WHEN** a user with a token completes a password reset
- **THEN** requests with the token receive HTTP 401

#### Scenario: Leaving and rejoining
- **WHEN** a member of GOAL and TEST with a personal token leaves GOAL, and is later invited back and accepts
- **THEN** after leaving, the token receives HTTP 404 for GOAL and keeps working for TEST; after rejoining, it reaches GOAL again

#### Scenario: Removed by the owner
- **WHEN** the owner of GOAL removes a member who has a personal token and also belongs to TEST
- **THEN** that token receives HTTP 404 for GOAL and keeps working for TEST

#### Scenario: Project archived
- **WHEN** the owner archives GOAL
- **THEN** every member's personal tokens receive HTTP 404 for GOAL and keep working for their other projects

#### Scenario: Last use
- **WHEN** a token is used to make a request
- **THEN** listing tokens shows a last use no more than one hour before that request

#### Scenario: Connection token outlives no project
- **WHEN** the owner of GOAL archives it while a member holds a connection token
- **THEN** the connection token keeps working for the member's other projects and receives HTTP 404 for GOAL

## ADDED Requirements

### Requirement: Endpoints for personal tokens only
In addition to the endpoints of requirement "Endpoints available to tokens", creating a project (spec `projects`), listing the agents one can see and adding one to a project (spec `agents`) SHALL accept a personal token sent straight to the API, and no other token. An agent token, a connection token, and any token on a request that comes through the MCP server SHALL receive HTTP 403 with the code `personal_token_only`, and nothing SHALL change.

#### Scenario: Personal token creates a project
- **WHEN** Alice's read-write personal token creates the project MNT
- **THEN** the response is HTTP 201, Alice owns MNT, and the token's next project list contains MNT

#### Scenario: Personal token adds an agent
- **WHEN** Alice's read-write personal token lists her agents and adds agent Fish, which shares GOAL with her, to MNT
- **THEN** Fish is listed, and becomes a member of MNT

#### Scenario: Agent token
- **WHEN** a read-write token of agent Fish creates a project, lists agents or adds an agent to a project
- **THEN** each request receives HTTP 403 with the code `personal_token_only` and nothing changes

#### Scenario: Connection token
- **WHEN** a connection token of Alice's read-write connection creates a project
- **THEN** the response is HTTP 403 with the code `personal_token_only` and no project is created

#### Scenario: Through the MCP server
- **WHEN** a request to create a project carries Alice's read-write personal token and the MCP server's service key
- **THEN** the response is HTTP 403 with the code `personal_token_only` and no project is created

#### Scenario: Read-only personal token
- **WHEN** Alice's read-only personal token lists her agents and then creates a project
- **THEN** the agents are listed, and the creation receives HTTP 403 with the code `insufficient_scope` and creates nothing
