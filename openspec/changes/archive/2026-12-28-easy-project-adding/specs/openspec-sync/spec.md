## MODIFIED Requirements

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
