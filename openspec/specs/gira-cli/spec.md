# gira-cli Specification

## Purpose

`bin/gira` is Goalner's command-line tool for people. It works on Goalner and on local repositories in the user's name, through command groups such as `project`. Its first command prepares a repository and a Goalner project for agents in one go.

## Requirements

### Requirement: Command groups
`bin/gira` SHALL take a group and a command: `bin/gira <group> <command> [arguments]`. The `project` group SHALL have the command `init`.
- `bin/gira`, `bin/gira help` and `bin/gira --help` SHALL list every group with its commands, and end with exit status 0.
- `bin/gira <group>` without a command SHALL list that group's commands, and end with exit status 0.
- `bin/gira <group> <command> --help` SHALL show that command's usage, and end with exit status 0.

#### Scenario: Listing
- **WHEN** a person runs `bin/gira`
- **THEN** it lists the group `project` with its command `init`, and ends with exit status 0

#### Scenario: Group without a command
- **WHEN** a person runs `bin/gira project`
- **THEN** it lists `init` with a one-line description, and ends with exit status 0

#### Scenario: Command usage
- **WHEN** a person runs `bin/gira project init --help`
- **THEN** it shows the usage of `project init` with its options, and ends with exit status 0

### Requirement: Unknown groups, commands and options
An unknown group, an unknown command of a known group, or an unknown option SHALL end `bin/gira` with exit status 1. It SHALL name what it did not know and list what the group, or the tool, offers. Nothing SHALL be changed and no request SHALL be sent.

#### Scenario: Unknown group
- **WHEN** a person runs `bin/gira projects init MNT`
- **THEN** it ends with exit status 1, naming `projects` as unknown and listing the group `project`, and sends no request

#### Scenario: Unknown command
- **WHEN** a person runs `bin/gira project add MNT`
- **THEN** it ends with exit status 1, naming `add` as unknown and listing `init`, and sends no request

### Requirement: Runs from any folder
`bin/gira` SHALL need only Ruby's standard library, not the application's bundle. It SHALL work when started by its path from any folder.

#### Scenario: Another repository
- **WHEN** a person in `~/dev/mynewthing`, where no `bundle install` was run, runs `~/dev/goalner/bin/gira project init MNT .`
- **THEN** the command runs

### Requirement: Goalner address and token
`bin/gira` SHALL read Goalner's address from `GOALNER_URL` and a personal API token from `GOALNER_TOKEN`, and SHALL accept only the addresses `bin/sync-specs` accepts (spec `openspec-sync`, "Only encrypted or local addresses"). A missing variable or a refused address SHALL end it with exit status 1 before any change or request, naming the variable or giving the reason. It SHALL never print the token.

#### Scenario: Token missing
- **WHEN** a person runs `bin/gira project init MNT ~/dev/mynewthing` with `GOALNER_URL` set and no `GOALNER_TOKEN`
- **THEN** it ends with exit status 1, naming `GOALNER_TOKEN` and saying that a read-write personal token is created in Goalner under Settings, API tokens, and changes nothing

#### Scenario: Unencrypted address
- **WHEN** `GOALNER_URL` is `http://192.168.1.20:3000`
- **THEN** it ends with exit status 1, saying that a non-local Goalner must be reached over `https://`, and changes nothing

#### Scenario: Rejected token
- **WHEN** `GOALNER_TOKEN` is revoked
- **THEN** it ends with exit status 1, saying that Goalner rejected the token, and changes nothing

### Requirement: Project init arguments
`bin/gira project init KEY [PATH]` SHALL take the project's short name and, optionally, a folder. It SHALL also take `--title <title>`, `--agent <name or id>` (repeatable) and `--yes`. A short name that is not 2 to 10 uppercase Latin letters and digits starting with a letter SHALL end it with exit status 1, changing nothing. The title SHALL default to the folder's name.

#### Scenario: Default title
- **WHEN** a person runs `bin/gira project init MNT ~/dev/mynewthing`
- **THEN** the project it creates is titled "mynewthing"

#### Scenario: Given title
- **WHEN** a person runs `bin/gira project init MNT ~/dev/mynewthing --title "My new thing"`
- **THEN** the project it creates is titled "My new thing"

#### Scenario: Invalid short name
- **WHEN** a person runs `bin/gira project init mnt-1 ~/dev/mynewthing`
- **THEN** it ends with exit status 1, saying what a short name may contain, and changes nothing

### Requirement: Confirmation for the current folder
Without PATH, `project init` SHALL ask whether to init the project in the current folder, naming the short name and the folder's full path, and SHALL go on only on the answer `y` or `yes` in any letter case. Any other answer SHALL end it with exit status 1, changing nothing. `--yes` SHALL skip the question. When its input is not a terminal and `--yes` is not given, it SHALL end with exit status 1 without asking, saying to give PATH or `--yes`.

#### Scenario: Confirmed
- **WHEN** a person runs `bin/gira project init MNT` in `/home/me/dev/mynewthing` and answers `y` to "Init project MNT in /home/me/dev/mynewthing? [y/N]"
- **THEN** the command works on `/home/me/dev/mynewthing`

#### Scenario: Declined
- **WHEN** the person answers with an empty line
- **THEN** it ends with exit status 1 and changes nothing

#### Scenario: Given a folder
- **WHEN** a person runs `bin/gira project init MNT ~/dev/mynewthing`
- **THEN** it asks nothing

#### Scenario: From a script
- **WHEN** a script runs `bin/gira project init MNT` with its input from a pipe and without `--yes`
- **THEN** it ends with exit status 1, saying to give PATH or `--yes`, and changes nothing

### Requirement: Checks before changes
Before changing anything, `project init` SHALL check that:
- the folder is not inside another repository;
- a repository with commits has a `main` branch;
- the runner configuration can be read;
- every `--agent` names exactly one agent, and at most one of the token's projects has the short name;
- when `main` has no `openspec/`, `main` is checked out and the `openspec` command is available.

Any failed check SHALL end it with exit status 1, naming the problem, and SHALL change nothing.

#### Scenario: Branch other than main
- **WHEN** the folder is a repository whose only branch is `master`
- **THEN** it ends with exit status 1, saying that every change is cut from `main` and that `git branch -m master main` renames the branch, and changes nothing

#### Scenario: Folder inside another repository
- **WHEN** PATH is `~/dev/goalner/tmp/new`, inside the repository `~/dev/goalner`
- **THEN** it ends with exit status 1, naming `~/dev/goalner` as the repository the folder is in, and changes nothing

#### Scenario: Unknown agent
- **WHEN** `--agent Pike` is given and the person can see no agent named Pike
- **THEN** it ends with exit status 1, naming Pike and listing the agents the person can see, and creates neither a commit nor a project

#### Scenario: Agent name shared
- **WHEN** `--agent Fish` is given and the person can see two agents named Fish
- **THEN** it ends with exit status 1, listing both with their ids and projects, and changes nothing

#### Scenario: OpenSpec missing on another branch
- **WHEN** `main` has no `openspec/` and the checked-out branch is `feature`
- **THEN** it ends with exit status 1, saying to check out `main` and run it again, and changes nothing

#### Scenario: No openspec command
- **WHEN** `main` has no `openspec/` and the `openspec` command is not installed
- **THEN** it ends with exit status 1, saying how to install OpenSpec, and changes nothing

### Requirement: Prepare the repository
`project init` SHALL create the folder when it does not exist, and SHALL run `git init -b main` in it when it is not a git repository. A repository without a commit SHALL get a first, empty commit on `main`. A repository whose `main` has a commit SHALL be left as it is.

#### Scenario: New folder
- **WHEN** a person runs `bin/gira project init MNT ~/dev/mynewthing` and the folder does not exist
- **THEN** the folder exists as a git repository whose `main` has a first commit

#### Scenario: Existing repository
- **WHEN** the folder is a repository whose `main` has commits
- **THEN** no commit is added for the repository

### Requirement: Set up OpenSpec
When `main` has no `openspec/` folder, `project init` SHALL run `openspec init --tools claude --scope project` in the folder, and SHALL commit to `main` exactly the files that it created. Changes the folder already had, staged or not, SHALL stay as they were and SHALL NOT be committed. When `main` already has `openspec/`, the command SHALL not run `openspec init`.

#### Scenario: New repository
- **WHEN** a folder without `openspec/` is prepared
- **THEN** `main` gets one commit holding the `openspec/` and `.claude/` files that `openspec init` created

#### Scenario: Work in progress kept out
- **WHEN** the folder has an uncommitted change to `app.rb` and no `openspec/`
- **THEN** the OpenSpec commit holds only the files `openspec init` created, and `app.rb` is still uncommitted

#### Scenario: OpenSpec already set up
- **WHEN** `main` already has `openspec/`
- **THEN** the command does not run `openspec init` and adds no commit for it

### Requirement: Create or reuse the project
`project init` SHALL create the project in Goalner with the short name and the title when none of the projects the token reaches has that short name. It SHALL print the project's address in the app. When exactly one of them has it, it SHALL reuse that project, saying so, and SHALL create none. When several have it, the check before changes SHALL end the command.

#### Scenario: New project
- **WHEN** the person has no project MNT
- **THEN** a project MNT titled after the folder exists, the person is its owner, and the command prints its address

#### Scenario: Existing project
- **WHEN** the person is a member of a project MNT
- **THEN** no project is created, the command says it reuses MNT, and the following steps use it

#### Scenario: Read-only token
- **WHEN** `GOALNER_TOKEN` is read-only and no project MNT exists
- **THEN** the command ends with exit status 1, saying that a read-write token is needed, and the repository steps already done stay done

### Requirement: Add agents to the project
Each agent named with `--agent` SHALL become a member of the project. An agent that already is SHALL be reported as such. Names SHALL match the agents the person can see, in any letter case, and an agent's id SHALL name it too. Without `--agent`, no agent SHALL be added, and the command SHALL say how to add one.

#### Scenario: Agent added
- **WHEN** a person runs `bin/gira project init MNT ~/dev/mynewthing --agent fish` and can see agent Fish
- **THEN** Fish is a member of MNT

#### Scenario: No agent named
- **WHEN** a person runs the command without `--agent`
- **THEN** MNT has no agent, and the command says that `--agent <name>` adds one

### Requirement: Register the clone
When the runner configuration (spec `agent-worker`, "Register a runner") has a runner for the same Goalner address, `project init` SHALL add the folder as the clone of the short name, keeping the runner's other entries. When none exists, it SHALL print the `bin/goalner-worker register` command, with `--url`, `--token <runner secret>` and `--clone <KEY>=<path>`. A short name already registered with another path SHALL be refused by the check before changes.

#### Scenario: Runner present
- **WHEN** the configuration has the runner "laptop" for `GOALNER_URL` with the clone TEST
- **THEN** it then has the clones TEST and MNT, with MNT at the folder's full path

#### Scenario: No runner
- **WHEN** the configuration has no runner for `GOALNER_URL`
- **THEN** the configuration is unchanged, and the command prints the register command for that address with `--clone MNT=<the folder>`

#### Scenario: Short name taken by another clone
- **WHEN** the runner already has the clone MNT at `~/dev/other`
- **THEN** the command ends with exit status 1 before any change, naming `~/dev/other`

### Requirement: Report and next steps
`project init` SHALL print one line for each step, saying whether it was done or already done. At the end it SHALL print the command that starts each added agent, and that running workers of those agents need a restart to see the project. It SHALL end with exit status 0 when every step is done.

#### Scenario: Next steps
- **WHEN** the command added Fish to MNT and registered the clone
- **THEN** it prints `bin/goalner-worker Fish`, says that a running worker of Fish must be restarted to see MNT, and ends with exit status 0

### Requirement: Running again
Running `project init` again with the same arguments SHALL do no step twice: no second commit, project, membership or clone. It SHALL finish what an earlier run left undone. When a step fails, the command SHALL end with exit status 1, naming the step and the reason, and the steps done before it SHALL stay done.

#### Scenario: Run twice
- **WHEN** a person runs the same `bin/gira project init MNT ~/dev/mynewthing --agent Fish` twice
- **THEN** the second run reports every step as already done, changes nothing, and ends with exit status 0

#### Scenario: Goalner down halfway
- **WHEN** Goalner cannot be reached after the repository was prepared, and the person runs the command again once it is back
- **THEN** the first run ends with exit status 1 saying Goalner cannot be reached, and the second creates the project without adding a commit
