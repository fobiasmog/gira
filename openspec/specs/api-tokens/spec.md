# api-tokens Specification

## Purpose

Lets users give scripts and integrations access to the API on their behalf through personal tokens that are limited to one project, an access level and a lifetime, and that can be revoked, while the web client keeps using its session.

## Requirements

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

### Requirement: Token creation requires the current password
Creating a token SHALL require the user's current password. A wrong password SHALL reject the request without creating a token and SHALL count as a failed attempt toward account lockout as defined in `user-auth`. While the account is locked, creation SHALL be refused with the same error even when the password is correct.

#### Scenario: Wrong password
- **WHEN** a signed-in user requests a token with a wrong current password
- **THEN** the request is rejected with a validation error on the current password, no token is created, and the account's failed-attempt count increases by one

#### Scenario: Locked account
- **WHEN** a user whose account is locked requests a token with the correct password
- **THEN** the request is rejected with the same validation error as for a wrong password and no token is created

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

### Requirement: Authenticate API requests with a token
A request SHALL be authenticated by a token only through the header `Authorization: Bearer <token>`. Such a request SHALL be authenticated by the token alone: its session cookie SHALL be ignored and it SHALL NOT need a CSRF token. An unknown, expired or revoked token SHALL receive HTTP 401 with the JSON error envelope. A token sent in the URL or the request body SHALL NOT authenticate.

#### Scenario: Write without a CSRF token
- **WHEN** a client sends a POST that creates a task with a valid read-write token and no CSRF token
- **THEN** the task is created

#### Scenario: Invalid token with a valid session cookie
- **WHEN** a request carries an unknown token and also a valid session cookie
- **THEN** the response is HTTP 401 and the session is not used

#### Scenario: Expired token
- **WHEN** a request carries a token whose expiry has passed
- **THEN** the response is HTTP 401 with the JSON error envelope

#### Scenario: Token in the query string
- **WHEN** a client without a session sends a valid token as a query parameter and no `Authorization` header
- **THEN** the response is HTTP 401

#### Scenario: Web client unchanged
- **WHEN** the web client sends a request with its session cookie and CSRF token and no `Authorization` header
- **THEN** the request is authenticated by the session exactly as without this capability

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

### Requirement: Token access level
A read-only token SHALL be allowed only GET and HEAD requests. A read-write token SHALL be allowed every method on the endpoints that accept tokens. Any other request made with a read-only token SHALL receive HTTP 403 and SHALL have no effect. Changes made with a token SHALL be attributed to the token's owner, as if made by them in the web client.

#### Scenario: Read-only token writes
- **WHEN** a read-only token for GOAL creates a task in GOAL
- **THEN** the response is HTTP 403 and no task is created

#### Scenario: Read-only token reads
- **WHEN** a read-only token for GOAL requests GOAL's board
- **THEN** the board is returned

#### Scenario: Attribution
- **WHEN** a read-write token owned by Alice adds a comment to a task
- **THEN** the comment's author is Alice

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

### Requirement: Token storage and secrecy
The system SHALL store only a one-way digest of each token's value, never the value itself. Token values SHALL start with the prefix `glnr_`, so that leaked values can be recognised, and SHALL contain at least 160 bits of randomness. Token values SHALL NOT appear in logs or error reports.

#### Scenario: Stored data
- **WHEN** an operator reads the stored token records
- **THEN** no record contains a value that authenticates a request

#### Scenario: Logged request
- **WHEN** a request authenticated by a token is logged or produces an error report
- **THEN** neither contains the token's value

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

### Requirement: Token rate limits
A user SHALL be able to create at most 10 personal tokens per hour. Each access token of a connection SHALL be exchanged for connection tokens at most 60 times per hour. Each token SHALL be able to make at most 300 requests per minute. Requests over a limit SHALL receive HTTP 429 and SHALL NOT be processed.

#### Scenario: Request burst
- **WHEN** a token makes its 301st request within one minute
- **THEN** the request receives HTTP 429 and has no effect

#### Scenario: Creation burst
- **WHEN** a user requests an eleventh token within one hour
- **THEN** the request receives HTTP 429 and no token is created

#### Scenario: Exchange burst
- **WHEN** the MCP server exchanges the same access token a 61st time within one hour
- **THEN** the response is HTTP 429 and no token is issued

### Requirement: Connection tokens
A connection token SHALL be issued only to the MCP server, in exchange for a valid access token of an MCP connection (spec `mcp-authorization`), presented together with the MCP server's service key. An access token SHALL count as valid for the exchange whichever of Goalner's current or previous signing keys signed it. A connection token SHALL reach the projects and access level of that connection. It SHALL expire no later than that access token, and SHALL stop authenticating when the connection ends. Every other rule of this spec SHALL apply to it as to a personal token.

#### Scenario: Exchange
- **WHEN** the MCP server presents its service key and a valid access token of Alice's read-write connection
- **THEN** it receives a connection token that expires no later than the access token, and requests with it act as Alice in all of her non-archived projects

#### Scenario: Wrong service key
- **WHEN** a request presents a valid access token with a missing or wrong service key
- **THEN** the response is HTTP 401 and no token is issued

#### Scenario: Ended connection
- **WHEN** the MCP server presents an access token of a connection that has ended
- **THEN** the response is HTTP 401 and no token is issued

#### Scenario: Disconnected while in use
- **WHEN** Alice disconnects a connection whose connection token has not yet expired
- **THEN** the next request with that connection token receives HTTP 401

#### Scenario: Read-only connection
- **WHEN** a connection token of a read-only connection is used to create a task
- **THEN** the response is HTTP 403 with the code `insufficient_scope`

#### Scenario: Not a personal token
- **WHEN** a user with connection tokens lists their API tokens
- **THEN** no connection token is listed, and connection tokens do not count toward the limit of 20

#### Scenario: Previous signing key
- **WHEN** Goalner's signing key has just been replaced, and the MCP server presents a live access token that the previous key signed
- **THEN** it receives a connection token

### Requirement: Agent tokens follow the token rules
An agent token (spec `agents`) SHALL be a token whose owner is the agent. The following rules of this spec SHALL apply to it as to a personal token:
- authentication by header;
- the access level and attribution to the owner;
- the endpoints available to tokens;
- file downloads within the projects it reaches;
- storage and secrecy;
- the limit on requests per token.

Its issue, reach, channels, listing, revocation and lifetime SHALL follow spec `agents`. Agent tokens SHALL NOT appear in any user's list of personal tokens and SHALL NOT count toward any user's personal token limits.

#### Scenario: Read-only agent token writes
- **WHEN** a read-only token of agent Fish creates a task in GOAL
- **THEN** the response is HTTP 403 and no task is created

#### Scenario: Project administration
- **WHEN** a read-write token of agent Fish renames GOAL, invites someone, removes a member, adds a column, or lists or creates API tokens
- **THEN** each request receives HTTP 403 and nothing changes

#### Scenario: Not a personal token
- **WHEN** Bob, who issued two tokens for agent Fish, lists his API tokens
- **THEN** neither of Fish's tokens is listed, and they do not count toward Bob's limit of 20

#### Scenario: Stored value
- **WHEN** an agent token is issued
- **THEN** its value starts with `glnr_`, and only a one-way digest of it is stored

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
