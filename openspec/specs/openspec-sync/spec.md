# openspec-sync Specification

## Purpose

Defines `bin/sync-specs`, the command that brings the OpenSpec changes written in a working copy, in a terminal or another harness, into a Goalner project that does not have them yet, whether Goalner runs locally or is hosted elsewhere.

## Requirements

### Requirement: Run the command
`bin/sync-specs [<name>...] [--project <id>] [--dry-run]` SHALL work on the nearest folder `openspec/changes/` at or above the current directory, reading the files as they are in the working copy, uncommitted ones included, without using git. Without such a folder, with an unknown option, or with a `--project` value that is not a positive whole number, it SHALL end with exit status 1, saying so and showing its usage, and SHALL contact no Goalner.

#### Scenario: Run inside a repository
- **WHEN** a person runs `bin/sync-specs` in `~/dev/mynewthing/app`, and `~/dev/mynewthing` holds `openspec/changes/`
- **THEN** the command works on the change folders of `~/dev/mynewthing/openspec/changes/`

#### Scenario: Uncommitted change
- **WHEN** `openspec/changes/export-csv/` was written in a terminal and never committed
- **THEN** the command takes `export-csv` as it is on disk

#### Scenario: No OpenSpec folder
- **WHEN** a person runs `bin/sync-specs` in a directory with no `openspec/changes/` at or above it
- **THEN** the command ends with exit status 1, saying that it found no `openspec/changes/` folder, and sends no request

#### Scenario: Invalid project id
- **WHEN** a person runs `bin/sync-specs --project MNT`
- **THEN** the command ends with exit status 1, saying that `--project` takes the project's id, and sends no request

### Requirement: Goalner address and token
The command SHALL read Goalner's address from `GOALNER_URL` and a personal API token from `GOALNER_TOKEN`. When either is missing, it SHALL end with exit status 1, naming it and saying that a read-write personal token for the project is created in Goalner's settings. It SHALL never print the token.

#### Scenario: Token missing
- **WHEN** a person runs `bin/sync-specs` with `GOALNER_URL` set and no `GOALNER_TOKEN`
- **THEN** the command ends with exit status 1, naming `GOALNER_TOKEN` and saying how to create a read-write personal token, and sends no request

#### Scenario: Hosted Goalner
- **WHEN** `GOALNER_URL` is `https://goalner.example.com` and `GOALNER_TOKEN` holds a read-write token for TEST
- **THEN** the command works with that Goalner as with a local one

### Requirement: Only encrypted or local addresses
The command SHALL accept a `GOALNER_URL` that uses `https://`, or one that uses `http://` with the host `localhost` or a loopback address (`127.0.0.0/8`, `::1`). For any other address, it SHALL end with exit status 1 before sending any request, saying that the token would travel unencrypted and that a non-local Goalner must be reached over `https://`.

#### Scenario: Unencrypted address
- **WHEN** `GOALNER_URL` is `http://goalner.example.com`
- **THEN** the command ends with exit status 1, saying that a non-local Goalner must be reached over `https://`, and sends no request

#### Scenario: Unencrypted address on the local network
- **WHEN** `GOALNER_URL` is `http://192.168.1.20:3000`
- **THEN** the command ends with exit status 1 in the same way, and sends no request

#### Scenario: Local address
- **WHEN** `GOALNER_URL` is `http://localhost:3000` or `http://127.0.0.1:3000`
- **THEN** the command goes on and contacts that Goalner

#### Scenario: Other scheme
- **WHEN** `GOALNER_URL` is `ftp://goalner.example.com` or `goalner.example.com`
- **THEN** the command ends with exit status 1, saying that the address must start with `https://`, or `http://` for a local Goalner, and sends no request

### Requirement: The token's project
The command SHALL sync into the token's project: the one whose id `--project` gives, or without it the one project the token reaches, named by its short name in the output. It SHALL end with exit status 1 and import nothing when Goalner rejects the token, saying so, or when the token reaches no project of that id, or, without an id, more or fewer than one project. In the last cases it SHALL list the projects the token reaches with their ids and say to choose one with `--project <id>`.

#### Scenario: Personal token
- **WHEN** `GOALNER_TOKEN` is Alice's personal token, Alice is a member of TEST, whose id is 4, and of OPS, and a person runs `bin/sync-specs --project 4`
- **THEN** the command syncs into TEST and says so

#### Scenario: One project reached
- **WHEN** `GOALNER_TOKEN` reaches TEST alone and no `--project` is given
- **THEN** the command syncs into TEST and says so

#### Scenario: Rejected token
- **WHEN** `GOALNER_TOKEN` is revoked
- **THEN** the command ends with exit status 1, saying that Goalner rejected the token, and imports nothing

#### Scenario: Token of several projects
- **WHEN** `GOALNER_TOKEN` reaches both TEST and OPS and no `--project` is given
- **THEN** the command ends with exit status 1, listing TEST and OPS with their ids and titles and saying to choose one with `--project <id>`, and imports nothing

#### Scenario: Project out of reach
- **WHEN** a person runs `bin/sync-specs --project 99` and the token reaches no project with id 99
- **THEN** the command ends with exit status 1, listing the projects the token reaches with their ids, and imports nothing

### Requirement: Change folders
Without a name, the command SHALL take every folder directly under `openspec/changes/` except `archive` and folders whose names start with `.`, in name order. With names, it SHALL take only those folders, each once. When a name has no such folder, or is `archive`, the command SHALL end with exit status 1 before importing anything, naming it and listing the folders it found.

#### Scenario: Every folder
- **WHEN** `openspec/changes/` holds `add-labels`, `export-csv` and `archive`, and a person runs `bin/sync-specs`
- **THEN** the command takes `add-labels`, then `export-csv`, and nothing under `archive`

#### Scenario: Named folder
- **WHEN** a person runs `bin/sync-specs export-csv`
- **THEN** the command takes `export-csv` only

#### Scenario: Unknown name
- **WHEN** a person runs `bin/sync-specs export-csv no-such-change`
- **THEN** the command ends with exit status 1, naming `no-such-change` and listing `add-labels` and `export-csv`, and imports nothing, not even `export-csv`

### Requirement: Changes already in Goalner
The command SHALL skip a folder, printing that it is skipped and why, when the token's project has an open change of the folder's name, or when the folder's `tasks.md` carries a Goalner mark (spec `openspec-changes`, "Goalner keys in the tasks text"). It SHALL skip it the same way when the folder is named on the command line. A skipped folder SHALL NOT be sent to Goalner or changed.

#### Scenario: Open change of that name
- **WHEN** TEST holds the open change `add-labels`, and a person runs `bin/sync-specs`
- **THEN** `add-labels` is skipped with a message saying that it is already open in Goalner, and Goalner's `add-labels` is unchanged

#### Scenario: Named and already open
- **WHEN** TEST holds the open change `add-labels`, and a person runs `bin/sync-specs add-labels`
- **THEN** `add-labels` is skipped with that message, and the command ends with exit status 0

#### Scenario: Marked tasks.md
- **WHEN** the `tasks.md` of `fix-login` carries `<!-- goalner:TEST-40 -->`, and TEST has no open change `fix-login` because it was archived in Goalner
- **THEN** `fix-login` is skipped with a message saying that its `tasks.md` carries Goalner marks of a change that is no longer open, and nothing is sent for it

#### Scenario: Name of an archived change
- **WHEN** TEST holds only an archived change `add-tags`, and the folder `add-tags` carries no mark
- **THEN** `add-tags` is imported as a new open change

### Requirement: Import a folder
For each folder it takes and does not skip, the command SHALL import the change of the folder's name into the token's project (spec `openspec-changes`, "Import a change"). It SHALL send `proposal.md` as `proposal`, `design.md` as `design`, each `specs/<capability path>/spec.md` under `specs`, and `tasks.md` as `tasks`. Each text SHALL be sent exactly as read, and a file that does not exist SHALL NOT be sent. A folder without `tasks.md` SHALL be sent an empty `tasks` text.

#### Scenario: Every file
- **WHEN** the folder `export-csv`, unknown to TEST, holds `proposal.md`, `design.md`, `specs/export/spec.md`, `specs/identity/user-auth/spec.md` and `tasks.md` with two sections
- **THEN** TEST holds the open change `export-csv` in Proposed with two cards and the files `proposal.md`, `design.md`, `specs/export/spec.md` and `specs/identity/user-auth/spec.md`, imported by the token's owner

#### Scenario: No tasks.md
- **WHEN** the folder `add-tags` holds only `proposal.md`
- **THEN** TEST holds the open change `add-tags` with the file `proposal.md` and no cards

#### Scenario: No OpenSpec files
- **WHEN** the folder `notes` holds none of `proposal.md`, `design.md`, `tasks.md` or a `specs/**/spec.md`
- **THEN** `notes` is skipped with a message saying that it holds no OpenSpec files, and nothing is sent for it

### Requirement: Marks written back
After an import succeeds, the command SHALL replace the folder's `tasks.md` with the marked text Goalner returned, exactly as returned, and SHALL say that `tasks.md` was marked and should be committed. It SHALL NOT create a `tasks.md` for a folder that had none. It SHALL NOT commit, stage or otherwise use git. When the file cannot be written, it SHALL report it as a failure of that folder.

#### Scenario: Marked
- **WHEN** `export-csv` is imported and its section "1. Model" becomes TEST-20 and its item 1.1 TEST-21
- **THEN** `openspec/changes/export-csv/tasks.md` holds `## 1. Model <!-- goalner:TEST-20 -->` and `- [ ] 1.1 Add the table <!-- goalner:TEST-21 -->`, and is otherwise unchanged

#### Scenario: Synced again
- **WHEN** a person runs `bin/sync-specs` again after `export-csv` was imported
- **THEN** `export-csv` is skipped as already open in Goalner, and no new card is created

#### Scenario: Not committed
- **WHEN** `export-csv` is imported in a git working copy
- **THEN** its marked `tasks.md` is changed in the working copy, and nothing is staged or committed

### Requirement: Refused imports
When Goalner refuses the import of a folder for that folder alone, the command SHALL print the folder's name with Goalner's reason, including the fields and lines it names, and SHALL go on with the next folder. Examples are a validation error or a conflict. A file that is not valid UTF-8 SHALL be refused by the command itself, naming the file, without sending the folder.

#### Scenario: Invalid name
- **WHEN** `openspec/changes/` holds the folders `Add_Labels` and `export-csv`
- **THEN** `Add_Labels` is reported as refused with Goalner's validation error on the name, and `export-csv` is imported

#### Scenario: Over a limit
- **WHEN** the `proposal.md` of `export-csv` holds 100,001 characters
- **THEN** `export-csv` is reported as refused with Goalner's error on the proposal, its `tasks.md` is unchanged, and the command goes on

#### Scenario: Not UTF-8
- **WHEN** the `design.md` of `export-csv` is not valid UTF-8
- **THEN** `export-csv` is reported as refused, naming `design.md`, and nothing is sent for it

### Requirement: Problems that stop the command
The command SHALL stop at once, with exit status 1, when Goalner cannot be reached, answers with a server error, rejects the token, refuses it as read-only, or answers that a rate limit is exceeded. It SHALL say why, and name the folders it imported before it stopped. It SHALL NOT take the remaining folders.

#### Scenario: Read-only token
- **WHEN** `GOALNER_TOKEN` is a read-only token for TEST, and `export-csv` is to be imported
- **THEN** the command stops with exit status 1, saying that a read-write token is needed, and imports nothing

#### Scenario: Goalner goes away
- **WHEN** `add-labels` was imported, and Goalner cannot be reached for `export-csv`
- **THEN** the command stops with exit status 1, saying that Goalner cannot be reached and that `add-labels` was imported, and the folders after `export-csv` are not taken

### Requirement: Dry run
With `--dry-run`, the command SHALL check the address, the token and the names as without it, and SHALL list each folder it takes as one it would import, with the files it would send, or as skipped, with the reason. It SHALL make no request that changes anything and SHALL write no file.

#### Scenario: Dry run
- **WHEN** TEST holds the open change `add-labels`, and a person runs `bin/sync-specs --dry-run` with the folders `add-labels` and `export-csv`
- **THEN** the output lists `add-labels` as skipped and `export-csv` as to be imported with its files, TEST holds no change `export-csv`, and its `tasks.md` is unchanged

### Requirement: Report and exit status
The command SHALL print one line for each folder it takes: imported, skipped or refused, with the reason for the last two. It SHALL end with a summary of how many folders were imported, skipped and refused. It SHALL end with exit status 0 when no folder was refused or failed, and with exit status 1 otherwise. Skipped folders SHALL NOT count as failures.

#### Scenario: Mixed run
- **WHEN** a run imports `export-csv`, skips `add-labels` and refuses `Add_Labels`
- **THEN** the output holds a line for each of the three and the summary "1 imported, 1 skipped, 1 refused", and the exit status is 1

#### Scenario: Nothing to do
- **WHEN** every folder is already open in Goalner
- **THEN** each is listed as skipped, and the exit status is 0
