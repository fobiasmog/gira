# agent-worker Specification

## Purpose
Defines `bin/goalner-worker`, the program that runs any agent by its name or id on a machine registered as a runner: it leases the agent, attaches to the workspace of the agent's change, runs each request as one headless Claude Code run, and continues the same request in the same session after any interruption.

## Requirements

### Requirement: Register a runner
`bin/goalner-worker register [--url <Goalner address>] [--token <runner secret>]` SHALL check the runner's secret with Goalner (spec `agent-runners`, "Runner authentication"), then save the runner in the configuration file and print the runner's name and the projects it has clones for. `--token` SHALL be required for an address that has no runner in the configuration. For an address that has one, `--token` SHALL be optional: without it, the saved secret SHALL be checked and kept, so that a project can be added later without the secret, which Goalner showed only once. `--url` SHALL be optional when the configuration holds exactly one runner, which the command then updates; with no runner saved, or several, a command without `--url` SHALL end with exit status 1, saying which addresses are saved. Options SHALL set the runner's workspaces root (`--workspaces <directory>`, by default `~/goalner/workspaces`) and the local clone of a project's repository (`--clone <project short name>=<path>`, repeatable). Registering again for an address SHALL keep the clones already saved, add the clones given, and replace the clone of a project given again. A new `--token` SHALL replace the saved secret, and a new `--workspaces` SHALL replace the saved root. The configuration file SHALL be `goalner/runners.yml` in `$XDG_CONFIG_HOME`, or in `~/.config` when that is not set. It SHALL hold a list of runners, one per Goalner address, and registering SHALL leave the other addresses' runners as they are. The worker SHALL create the file with permissions 600 and its directory with permissions 700. For every clone given whose working copy has no `openspec/` folder, the command SHALL print a reminder to run `openspec init` there and commit it before asking for steps, and SHALL save the clone all the same. The command SHALL end with exit status 1 and an explanation, writing nothing, when Goalner rejects the secret, when `--token` is missing for an address with no saved runner, or when a clone path is not a git working copy.

#### Scenario: Register
- **WHEN** a user runs `bin/goalner-worker register --url http://localhost:3000 --token glnr_runner_… --clone TEST=~/dev/goalner`
- **THEN** the command prints the runner's name, and `runners.yml` holds one runner for `http://localhost:3000` with that secret, the default workspaces root and the clone of TEST, readable and writable only by the user

#### Scenario: A second Goalner
- **WHEN** the user then registers a runner for `https://goalner.com`
- **THEN** `runners.yml` holds both runners

#### Scenario: Rejected secret
- **WHEN** the user registers with a secret that Goalner rejects
- **THEN** the command ends with exit status 1, says that Goalner rejected the secret, and `runners.yml` is unchanged

#### Scenario: A project added later
- **WHEN** the runner for `http://localhost:3000` is saved with a clone of TEST, and the user runs `bin/goalner-worker register --url http://localhost:3000 --clone MNT=~/dev/mynewthing` without `--token`
- **THEN** the saved secret is checked with Goalner and kept, and the runner has clones of both TEST and MNT

#### Scenario: A project added without the address
- **WHEN** the configuration holds only the runner for `http://localhost:3000`, and the user runs `bin/goalner-worker register --clone SCH=~/dev/schedule-app`
- **THEN** the saved secret is checked with Goalner and kept, and that runner has a clone of SCH too

#### Scenario: Unknown address without a secret
- **WHEN** the user registers `https://goalner.com`, which has no saved runner, without `--token`
- **THEN** the command ends with exit status 1, says that the runner's secret is needed for a new address, and `runners.yml` is unchanged

#### Scenario: No OpenSpec in the clone
- **WHEN** the user registers the clone `~/dev/mynewthing` of MNT, which has no `openspec/` folder
- **THEN** the command prints a reminder to run `openspec init` in `~/dev/mynewthing` and commit it, saves the clone, and ends with exit status 0

### Requirement: Configuration file safety
The worker SHALL refuse to run when its configuration file can be read or written by other users of the machine, naming the file and the command that fixes its permissions. The worker SHALL never print a runner secret or a run token, and SHALL never put a runner secret into the environment of a process it starts.

#### Scenario: Readable by others
- **WHEN** `runners.yml` has permissions 644, and the user starts the worker
- **THEN** the worker ends with exit status 1, naming the file and `chmod 600`

### Requirement: Start an agent
`bin/goalner-worker <agent>` SHALL run the agent that `<agent>` names, through the runner of the configuration file, or through the runner for `--url <Goalner address>` when several are configured. `<agent>` SHALL be one of the agents the runner can run (spec `agent-runners`, "Agents a runner can run"), named by:
- its id, when the argument is made of digits only;
- its name, in any letter case;
- `<project short name>/<name>`, for an agent of that project.

When a name fits several of those agents and exactly one of them belongs to a project with a clone in the configuration, the worker SHALL run that one. Otherwise, a name that fits several agents SHALL end the worker with exit status 1, listing each with the argument that names it alone, and a name that fits none SHALL end it with exit status 1, naming it and listing the agents the runner can run. Without an argument, the worker SHALL list the agents the runner can run, each with the short names of its projects, where it runs now and the command that starts it, and end with exit status 0. When the runner can run no agent, it SHALL say instead that agents are created in Goalner first, on a project's Agents screen, and end with exit status 1. Neither listing nor finding an agent by name SHALL lease it. An unknown command, or an option of the other command, SHALL end the worker with exit status 1, naming the command that takes the option or the command that was likely meant, and showing the usage.

The worker SHALL lease the agent (spec `agent-runners`, "Lease an agent") before doing anything else with it. It SHALL end with exit status 1 and a message, without leasing, when no runner is configured, or when several runners are configured and `--url` names none of them. It SHALL end with exit status 1 and a message when the lease is refused:
- for an agent that does not exist or that the runner's owner cannot see;
- for an agent leased to another runner, naming that runner and since when;
- for an agent whose change has its workspace on another runner, naming that runner.

It SHALL also end with exit status 1 when none of the agent's projects has a clone in the configuration, naming those projects, and showing the command that registers a clone of each, with its short name filled in, and the command that starts the agent again. When the runner's list of agents shows this, the worker SHALL not lease the agent; otherwise it SHALL release the lease it took. It SHALL refuse to start, with exit status 1 and before leasing, while another worker on the same machine runs the same agent through the same runner.

#### Scenario: No argument
- **WHEN** the runner "laptop" can run Fish, which is not running, and Heron, which runs on "laptop", and a user runs `bin/goalner-worker`
- **THEN** the worker lists Fish and Heron with TEST, where each runs and `bin/goalner-worker Fish` and `bin/goalner-worker Heron`, ends with exit status 0, and leases nothing

#### Scenario: No agents yet
- **WHEN** the runner's owner can see no agent, and a user runs `bin/goalner-worker`
- **THEN** the worker ends with exit status 1 and says to create agents in Goalner first, on a project's Agents screen

#### Scenario: By name
- **WHEN** a user runs `bin/goalner-worker fish`
- **THEN** the worker leases Fish and runs it

#### Scenario: Shared name
- **WHEN** TEST and OPS each have an agent named Fish, both projects have clones, and a user runs `bin/goalner-worker Fish`
- **THEN** the worker ends with exit status 1, lists `bin/goalner-worker TEST/Fish` and `bin/goalner-worker OPS/Fish`, and leases nothing

#### Scenario: Unknown name
- **WHEN** a user runs `bin/goalner-worker Owl`, and the runner can run no agent of that name
- **THEN** the worker ends with exit status 1, naming Owl and listing the agents the runner can run

#### Scenario: Leased elsewhere
- **WHEN** Fish has a live lease of the runner "desktop", and the user starts `bin/goalner-worker Fish` on "laptop"
- **THEN** the worker ends with exit status 1 and says that Fish is running on "desktop" and since when

#### Scenario: No clone
- **WHEN** Fish belongs only to OPS, and the configuration has no clone for OPS
- **THEN** the worker ends with exit status 1, shows `bin/goalner-worker register --clone OPS=<path>` and `bin/goalner-worker Fish`, and leases nothing

#### Scenario: Mistyped command
- **WHEN** the user runs `bin/goalner-worker register--url http://localhost:3000 --clone SCH=~/dev/schedule-app`
- **THEN** the worker ends with exit status 1, asks whether `bin/goalner-worker register --url http://localhost:3000 --clone SCH=~/dev/schedule-app` was meant, and leases nothing

#### Scenario: Started twice on one machine
- **WHEN** `bin/goalner-worker Fish` is running, and the user starts `bin/goalner-worker Fish` again on the same machine
- **THEN** the second worker ends with exit status 1, saying that Fish already runs here, and the first worker keeps its lease

### Requirement: Waiting for a request
While no run is in progress, the worker SHALL take a request (spec `change-requests`, "Take a request") with the run token in each of the agent's projects that has a clone, one round every 5 seconds, and SHALL start no Claude Code process. When Goalner cannot be reached or answers with a server error, the worker SHALL say so once, wait 10 seconds and double the wait up to 60 seconds, and say when Goalner answers again. When the run token receives HTTP 401, the worker SHALL lease the agent again, at most once in 10 minutes, and SHALL end with exit status 1 and the reason when it cannot.

#### Scenario: Nothing to do
- **WHEN** Fish's worker has taken no request for an hour
- **THEN** no Claude Code process has run, and Fish is listed as online

#### Scenario: Gone
- **WHEN** Fish's worker is waiting, and its machine loses its network
- **THEN** about 15 seconds later, with the default online window, Fish is listed as offline

#### Scenario: Goalner down
- **WHEN** Goalner stops answering for two minutes while Fish's worker waits
- **THEN** the worker says once that Goalner cannot be reached, keeps trying at most every 60 seconds, and says when it answers again

#### Scenario: Lease lapsed while asleep
- **WHEN** the machine sleeps for ten minutes, so Fish's lease lapses, and then wakes
- **THEN** the worker leases Fish again and carries on

### Requirement: Attach to a workspace
When a request arrives, the worker SHALL settle the workspace of its change (spec `agent-workspaces`) before running anything:
- when the change has no workspace, its path SHALL be `<workspaces root>/<project short name>/<change name>` and its branch the change's name. The worker SHALL create a git worktree there from the project's clone: on a new branch cut from the change's base branch, or on the existing branch when the path already holds a worktree of it. It SHALL then record the workspace in Goalner;
- when the change has an active workspace, the worker SHALL use its path. When the path is missing and its branch exists, it SHALL create the worktree there again and add the "files lost" note to the run (requirement "Run a request").

The worker SHALL finish the request as failed (spec `change-requests`, "Finish a request"), with a comment that names the problem, when the branch already exists but the path holds no worktree of it, when the path exists but is not a worktree of that branch, when the base branch does not exist in the clone, or when the branch of an active workspace no longer exists. It SHALL then run the repository's attach hook, `bin/goalner-attach` in the workspace, when that file exists and is executable, with the run's environment (requirement "Run a request"). When the hook exits with a status other than 0, the worker SHALL finish the request as failed with the last 2,000 characters of its output.

#### Scenario: First request of a change
- **WHEN** Fish takes the explore request of `export-csv` in TEST, whose base branch is `main` and which has no workspace
- **THEN** a worktree of the TEST clone exists at `<workspaces root>/TEST/export-csv` on a new branch `export-csv` cut from `main`, Goalner records it as the workspace of `export-csv`, and the attach hook has run there

#### Scenario: After a crash before recording
- **WHEN** the worker created the worktree of `export-csv` and was killed before recording it, and Fish's next worker takes the same request
- **THEN** the worker uses the existing worktree, records the workspace, and runs the request

#### Scenario: Branch taken
- **WHEN** a branch `export-csv` already exists in the clone, and no worktree of it is at the workspace path
- **THEN** the request is finished as failed with a comment naming the branch, and no worktree is created

#### Scenario: Attach hook fails
- **WHEN** the attach hook exits with status 1
- **THEN** the request is finished as failed with the end of the hook's output, and no Claude Code process is started

### Requirement: Run a request
Each request SHALL be one run of `claude -p` in the workspace:
- its prompt SHALL hold the request as JSON. On the first run of a session it SHALL also hold the worker's instructions for requests (requirement "One request per run"). It SHALL end with any notes: that the previous run was interrupted, that the workspace's files or the session's context were lost, or that exploring was restarted;
- it SHALL continue the session of the agent's stint (spec `agent-workspaces`, "Session of a stint") with `--resume <session id>` when a transcript of that session exists under `~/.claude/projects/`, and otherwise create it with `--session-id <session id>`. When the stint had earlier runs and no transcript exists, the "context lost" note SHALL be added, but never for a request marked as a restart (spec `change-requests`, "Restart mark on a request") or for an implement request, which starts a new session by design (requirement "Implement in a new conversation");
- when it creates the session for a request marked as a restart, the "restarted" note SHALL be added. It SHALL say that a person edited the idea and exploring started over in a new conversation, that the change's thread and history before the restart concern the earlier idea, and that files of the abandoned attempt may still be in the workspace and should be kept only where they fit the new idea;
- it SHALL get, on every run, the MCP configuration `.claude/goalner-worker.mcp.json` and the settings `.claude/goalner-worker.settings.json` of the worker's own checkout with `--strict-mcp-config`, and the agent's model and instructions when they are set;
- its environment SHALL be the worker's, with `GOALNER_TOKEN` set to the run token, `GOALNER_URL` and `GOALNER_MCP_URL` to the runner's Goalner, `GOALNER_WORKER_HOME` to the worker's checkout, and `GOALNER_TEST_DB_SUFFIX` to `c` followed by the change's id.

The worker SHALL save each run's full output under `log/agents/<agent id>/<request id>.jsonl` in its checkout. It SHALL show in the terminal a line with the time for each of its own events, the run's text, the lines of each tool call (requirement "Tool call lines"), and the run's duration and cost at its end.

#### Scenario: First run of a stint
- **WHEN** Fish's worker runs the explore request of `export-csv`, and no transcript of the stint's session exists
- **THEN** `claude -p` is started in the workspace with `--session-id` and the stint's session id, and its prompt holds the worker's instructions and the request

#### Scenario: Later run of the stint
- **WHEN** Fish's worker runs the reply request of `export-csv`, and the transcript of the stint's session exists
- **THEN** `claude -p` is started with `--resume` and the same session id, and with the same MCP configuration and settings as the first run

#### Scenario: No runner secret in the run
- **WHEN** a run starts
- **THEN** its environment holds the run token as `GOALNER_TOKEN` and no runner secret

#### Scenario: Model
- **WHEN** Fish's model is `opus`
- **THEN** every run of Fish's worker is started with `--model opus`

#### Scenario: Restarted exploring
- **WHEN** Fish's worker runs the explore request of `export-csv` that a restart created, after earlier requests of `export-csv` ran in Fish's previous session
- **THEN** `claude -p` is started with `--session-id` and the new session id, and its prompt holds the worker's instructions, the request and the "restarted" note, and not the "context lost" note

#### Scenario: Restart during a run
- **WHEN** a member changes the idea of `export-csv` while Fish's run works on its explore request
- **THEN** within 5 seconds the worker stops the run and starts the restarted explore request in the new session

#### Scenario: Restarted request continued
- **WHEN** the worker was stopped during the first run of a restarted explore request, after its transcript was written, and starts again for Fish
- **THEN** the worker continues the session with `--resume` and the "interrupted" note, and without the "restarted" note

### Requirement: One request per run
The worker's instructions SHALL tell the agent to do the step that the request's kind asks for on its change (explore, propose, reply, implement or archive) in the workspace. They SHALL tell it to commit only on the change's branch and never to push, open pull requests or merge into another branch. They SHALL tell it to finish the request with `finishRequest` and one comment, and to end its turn after finishing. They SHALL also tell it never to take another request, and to stop without finishing when it is told that its context is full and its change is blocked. The worker SHALL never finish a request that its run finished.

#### Scenario: Finished by the run
- **WHEN** a run finishes the explore request of `export-csv` with its questions and ends
- **THEN** the request is done with the run's comment, and the worker posts nothing on `export-csv`

### Requirement: Heartbeat and stopping a run
While a run is in progress, the worker SHALL take a request in the change's project every 5 seconds:
- when the take returns the same request, the run SHALL go on;
- when it returns no request, because the request was cancelled, the agent was released or the change is blocked, the worker SHALL stop the run;
- when it returns another request, the worker SHALL stop the run and then run that request.

When the take is answered with HTTP 401, because the lease ended, the worker SHALL lease the agent again as in requirement "Waiting for a request", stop the run, and continue the request in the same session with the new run token and the "interrupted" note. When the take fails in any other way, the run SHALL go on. To stop a run, the worker SHALL interrupt it, terminate its process group if it is still running 30 seconds later, and kill the process group 10 seconds after that.

#### Scenario: Cancelled
- **WHEN** a member cancels the implement request that Fish's run is working on
- **THEN** within 5 seconds the worker stops the run and waits for the next request

#### Scenario: Released
- **WHEN** a member releases Fish from `export-csv` during a run
- **THEN** within 5 seconds the worker stops the run, and the workspace of `export-csv` stays as it is

#### Scenario: Lease lapsed during a run
- **WHEN** Goalner could not be reached for six minutes during a run, so Fish's lease lapsed, and Goalner then answers the heartbeat with HTTP 401
- **THEN** the worker leases Fish again, stops the run, and resumes the same session with the new run token and the "interrupted" note

#### Scenario: Process ignores the interrupt
- **WHEN** a stopped run is still running 30 seconds after the interrupt
- **THEN** the worker terminates its process group, and kills it 10 seconds later if it is still running

### Requirement: After a run
When a run ends, the worker SHALL report a checkpoint of the workspace (spec `agent-workspaces`, "Checkpoints"). It SHALL then take a request. When the take returns the same request, the run ended without finishing it. The worker SHALL then continue the same session with the "interrupted" note after waiting 1, 5 and 15 minutes in turn, taking requests meanwhile as its heartbeat. After a third run in a row that leaves the request unfinished, it SHALL finish the request as failed, quoting at most 2,000 characters of what the last run reported. The count SHALL start again for each request.

#### Scenario: Dropped connection
- **WHEN** a run of the implement request of `export-csv` ends with a connection error, and the request is still taken by Fish
- **THEN** the worker reports a checkpoint, and a minute later resumes the same session with the "interrupted" note

#### Scenario: Three times
- **WHEN** three runs in a row leave the same request unfinished
- **THEN** the worker finishes the request as failed, quoting what the last run reported

### Requirement: Full context during a run
The settings of every run SHALL hold a `PreCompact` hook for automatic compaction that runs `bin/goalner-context-full` of the worker's checkout with the run token. When Goalner answers that the agent is blocked (spec `change-requests`, "Full context"), the hook SHALL stop the compaction, and the worker's next take SHALL no longer return the run's request. The worker SHALL then stop the run (requirement "Heartbeat and stopping a run"), and run the request that the take returned instead, if any.

#### Scenario: Context fills during a step
- **WHEN** a run's context fills up while Fish works on the implement request of `export-csv`, and Fish has no other request waiting
- **THEN** `export-csv` is blocked, the compaction does not run, the worker stops the run, and the implement request stays taken by Fish

#### Scenario: Another change waits
- **WHEN** a run's context fills up while Fish works on the implement request of `export-csv`, and `add-tags`, which Fish is on, has a waiting reply request
- **THEN** within 5 seconds the worker stops the run and runs the reply request of `add-tags` in its own workspace and session, and `export-csv` stays blocked

### Requirement: Stop and restart the worker
On an interrupt from the terminal or a termination signal, the worker SHALL stop the run as in requirement "Heartbeat and stopping a run", release the lease, and exit with status 0. The request SHALL stay taken. When the worker starts again for the same agent, the lease SHALL name that request, and the worker SHALL continue it in the same session with the "interrupted" note. A worker that was killed without releasing its lease SHALL be able to start again at once on the same runner (spec `agent-runners`, "One lease per agent"). When a run started by a killed worker is still running, the new worker SHALL stop it before it runs anything, so that two runs never continue one session at once.

#### Scenario: Ctrl-C and start again
- **WHEN** a user presses Ctrl-C while Fish's run works on the implement request of `export-csv`, and later runs `bin/goalner-worker Fish` again
- **THEN** the first worker released its lease and exited with status 0, and the new worker resumes the same session on the implement request with the "interrupted" note

#### Scenario: Killed
- **WHEN** Fish's worker is killed, and the user starts `bin/goalner-worker Fish` again a minute later on the same runner
- **THEN** the new worker leases Fish and continues the taken request

#### Scenario: Orphaned run
- **WHEN** Fish's worker was killed while its run kept going, and the user starts `bin/goalner-worker Fish` again
- **THEN** the new worker stops the old run before resuming the session

### Requirement: Remove finished workspaces
When it starts, and in each round while it waits for requests, the worker SHALL list its runner's workspaces to remove (spec `agent-workspaces`, "Removing workspaces"). For each one, it SHALL run the repository's detach hook, `bin/goalner-detach` in the workspace, when it exists and is executable. It SHALL then remove the worktree without forcing and mark the workspace as removed. When the worktree holds uncommitted changes, it SHALL leave it in place and mark the workspace as kept. When the path no longer exists, it SHALL mark the workspace as removed. The branch SHALL stay.

#### Scenario: Archived change
- **WHEN** a member archives `export-csv`, its worktree holds no uncommitted changes, and Fish's worker waits for requests on "laptop"
- **THEN** within 15 seconds the detach hook has run, the worktree is gone, the branch `export-csv` still exists, and the workspace is removed

#### Scenario: Uncommitted changes
- **WHEN** the worktree of the archived change `fix-login` holds an uncommitted file
- **THEN** the worktree stays in place, and the workspace of `fix-login` is kept

#### Scenario: Specs archived
- **WHEN** Fish finishes the archive request of `export-csv` as done
- **THEN** the worktree of `export-csv` stays in place, and its workspace is active

### Requirement: Goalner's workspace hooks
Goalner's repository SHALL provide `bin/goalner-attach`, which installs the gems and JavaScript packages the workspace needs and prepares the test databases named by `GOALNER_TEST_DB_SUFFIX`. It SHALL also provide `bin/goalner-detach`, which drops those test databases. Neither SHALL create, migrate or drop the development database, and both SHALL be safe to run more than once.

#### Scenario: Attach leaves development alone
- **WHEN** the attach hook runs in the workspace of a change whose branch adds a migration
- **THEN** the change's test databases have that migration, and the development database does not

### Requirement: Send the output to Goalner
The worker SHALL send to Goalner each line it prints in its terminal while it works on a request, as the output of that request (spec `run-logs`, "Send output"): its own events with their times, the output of the attach hook, the run's text, the lines of each tool call, each marked with the call it shows, and the run's duration and cost. The lines SHALL be sent exactly as printed. Besides them, the worker SHALL send only the results of tool calls (requirement "Send tool results"), which its terminal does not show. The worker works on a request from taking it, or resuming it after a start, until it leaves it: the request is finished, failed, cancelled or no longer the agent's, or the worker stops. When the worker moves from one request to another, the lines it prints after that SHALL go to the other request. Lines printed while the worker works on no request, such as leasing, waiting for requests and removing workspaces, SHALL only be printed.

The worker SHALL send waiting lines in batches, at most one batch every 2 seconds per request. Sending SHALL NOT hold up a run: while Goalner cannot be reached, the run goes on, and the worker SHALL keep up to 5,000 unsent lines and send them once Goalner answers, dropping the oldest beyond that. A batch Goalner refuses with HTTP 404 SHALL be dropped. When the worker stops, it SHALL try once to send the lines still waiting before it exits.

#### Scenario: Run in the app
- **WHEN** Fish's worker runs the implement request of `export-csv`, and the run reads `app/models/change.rb`
- **THEN** the request's output in Goalner holds the line saying that the session started, the line for the `Read` call with the file's path, marked with that call, and later the line with the run's duration and cost, as the terminal shows them

#### Scenario: Waiting is not sent
- **WHEN** Fish's worker leases Fish and waits for requests
- **THEN** the terminal shows the lease and "Waiting for requests", and no output is sent to Goalner

#### Scenario: Handed another request
- **WHEN** Goalner hands Fish the request of `add-tags` while Fish's worker runs the request of `export-csv`
- **THEN** the line saying that the run stops goes to the request of `export-csv`, and the lines of the next run go to the request of `add-tags`

#### Scenario: Goalner unreachable for a while
- **WHEN** Goalner cannot be reached for a minute while Fish's worker runs a request
- **THEN** the run goes on, and the lines it printed during that minute reach the request's output once Goalner answers again

### Requirement: Tool call lines
The worker SHALL show each tool call as `→ <tool>`, followed by what the call works on, never cut: the whole command of a Bash call, the path of a file the call reads or changes, the pattern of a search with the path it searches, and otherwise the call's main argument when it has one. A command of several lines SHALL be printed on as many lines, each later line indented to start under the command's first character.

#### Scenario: Long command
- **WHEN** a run of Fish's worker calls Bash with a command of 180 characters on one line
- **THEN** the terminal shows `→ Bash: ` followed by the whole command on one line

#### Scenario: Command of several lines
- **WHEN** a run calls Bash with a command of four lines that writes a file through a heredoc
- **THEN** the terminal shows four lines for the call: `→ Bash: ` with the command's first line, then its other three lines, each indented to start under the first line's first character

#### Scenario: Search
- **WHEN** a run calls Grep for the pattern `toast` in `app/frontend`
- **THEN** the terminal shows the call's line with the pattern `toast` and the path `app/frontend`

### Requirement: Send tool results
While it works on a request, the worker SHALL send Goalner the result of each tool call of the run, as the agent received it, with the call's id and a mark when the call failed (spec `run-logs`, "Send tool results"). The worker SHALL NOT print results in its terminal. A result longer than 100,000 characters SHALL be cut to its first 100,000 and marked as cut.

#### Scenario: Command output
- **WHEN** a run of Fish's worker calls Bash with `bin/rails test test/models/change_test.rb`, which prints 40 lines
- **THEN** Goalner gets those 40 lines as the result of that call, and the terminal shows only the call's line

#### Scenario: Failed call
- **WHEN** a run calls Read on a file that does not exist
- **THEN** Goalner gets the error the agent received as the call's result, marked as failed

#### Scenario: Long result
- **WHEN** a call returns 250,000 characters
- **THEN** Goalner gets the first 100,000 characters as the call's result, marked as cut

### Requirement: File changes as results
For a call that changes a file, the worker SHALL send the change in place of the call's result: for Edit, the text it replaced and the new text; for Write, the content it wrote. When the call failed, its result SHALL follow the change.

#### Scenario: Edit
- **WHEN** a run calls Edit on `app/models/change.rb`, replacing two lines with three
- **THEN** Goalner gets, as the call's result, the two replaced lines and the three new lines, each marked as replaced or new

#### Scenario: Failed edit
- **WHEN** an Edit call fails because the text to replace is not in the file
- **THEN** Goalner gets the replaced and new text followed by the error the agent received, marked as failed

### Requirement: Unsent tool results
The worker SHALL send results in the batches of their request's lines (requirement "Send the output to Goalner"). While Goalner cannot be reached, it SHALL keep up to 5,000,000 characters of unsent results apart from the unsent lines, and drop the oldest results beyond that. Results SHALL never cause lines to be dropped. When the worker stops, it SHALL try once to send the results still waiting.

#### Scenario: Goalner unreachable during long output
- **WHEN** Goalner cannot be reached while a run's calls return 6,000,000 characters of results and print 200 lines
- **THEN** once Goalner answers, it gets all 200 lines and the latest results, up to 5,000,000 characters, and not the oldest ones

### Requirement: Hidden secrets
The worker SHALL replace each run token it has held with `[run token]`, and its runner's secret with `[runner secret]`, wherever they appear in a line it prints or a result it sends. It SHALL NOT hide any other text.

#### Scenario: Environment printed
- **WHEN** a run calls Bash with `env`
- **THEN** the call's result in Goalner holds `GOALNER_TOKEN=[run token]`, and not the token

#### Scenario: Runner configuration read
- **WHEN** a run reads `~/.config/goalner/runners.yml`
- **THEN** the call's result in Goalner shows `[runner secret]` in place of the runner's secret

#### Scenario: Other secrets
- **WHEN** a run reads the workspace's `.env`, which holds `STRIPE_KEY=sk_test_123`
- **THEN** the call's result in Goalner holds `STRIPE_KEY=sk_test_123` unchanged

### Requirement: Merge the changes of a runner
When it starts, and in each round while it waits for requests, the worker SHALL take its runner's merges (spec `change-merges`, "Take a merge") one after another, carry each out in the project's clone, and report its outcome. It SHALL use git alone and start no Claude Code process. It SHALL push nothing and SHALL leave the change's own branch as it is. On one machine, one worker of a runner at a time SHALL merge; the others SHALL carry on without waiting for it.

#### Scenario: After archiving
- **WHEN** Fish has finished the archive request of `export-csv` as done, Fish's worker waits for requests, and a member asks to merge `export-csv` into `main`
- **THEN** the worker merges the branch `export-csv` into `main` in the TEST clone, the merge is done with the commit `main` is at, and the workspace of `export-csv` stays as it is

#### Scenario: Busy worker
- **WHEN** a merge is asked for while the only worker of "laptop" works on a request
- **THEN** the merge stays waiting, and the worker carries it out after it has finished with that request

#### Scenario: Two workers on one machine
- **WHEN** the workers of Fish and Heron both wait for requests on "laptop", and a merge is asked for
- **THEN** one of them carries it out, once

#### Scenario: Killed while merging
- **WHEN** the worker was killed after it moved `main` and before it reported the outcome, and a worker of "laptop" starts
- **THEN** it takes the merge again, finds nothing left to merge, adds no commit, and finishes the merge as done

#### Scenario: No clone
- **WHEN** the runner's configuration no longer has a clone for the merge's project
- **THEN** the merge fails with the reason `error` and a text that names the project

### Requirement: Merge strategies
The worker SHALL carry out a merge by its strategy:
- `squash` adds one commit with all that the change's branch adds;
- `merge` adds a merge commit, or only moves the target branch forward when it has no commits of its own since;
- `rebase` adds the branch's commits, with their authors and messages, leaving out merge commits and those the target already has.

When the target branch already has everything, the merge SHALL be done without a commit.

#### Scenario: Squash
- **WHEN** `export-csv` has five commits, `main` has moved on since, and the strategy is `squash`
- **THEN** `main` has one new commit, whose only parent is the earlier head of `main`

#### Scenario: Merge commit
- **WHEN** `main` has moved on since `export-csv` was cut from it, and the strategy is `merge`
- **THEN** `main` has a new merge commit with the earlier head of `main` and the head of `export-csv` as its parents

#### Scenario: Fast-forward
- **WHEN** `main` has no commit that `export-csv` lacks, and the strategy is `merge`
- **THEN** `main` is at the head of `export-csv`, with no merge commit

#### Scenario: Rebase
- **WHEN** `export-csv` has five commits, `main` has moved on since, and the strategy is `rebase`
- **THEN** `main` has five new commits with the authors and messages of the five, and the branch `export-csv` is where it was

#### Scenario: Nothing to merge
- **WHEN** everything in `export-csv` is already in `main`
- **THEN** `main` is unchanged, and the merge is done without a commit

### Requirement: Message of a squashed commit
A squashed commit SHALL have the message of the branch's commit when the branch has only one. Otherwise its message SHALL be the change's name, followed by the first line of each of the branch's commits, oldest first, and by each co-author they name, once. Its author SHALL be the git identity of the clone.

#### Scenario: Several commits
- **WHEN** `export-csv` has the commits "Add the export" and "Document the export", both with the same co-author, and is squashed
- **THEN** the new commit's message starts with the line `export-csv`, lists both first lines, and names the co-author once

#### Scenario: One commit
- **WHEN** the only commit of `fix-login` has the message "Fix the login redirect", and it is squashed
- **THEN** the new commit has that message

### Requirement: Target branch checked out
When the target branch is checked out in a working copy, the files there SHALL follow the merge, and uncommitted changes to files it does not touch SHALL be kept. When the merge would overwrite uncommitted changes or untracked files, or another git operation is unfinished there, it SHALL fail with the reason `uncommitted`. When that working copy is a change's workspace, it SHALL fail with the reason `target_in_use`.

#### Scenario: Main is checked out
- **WHEN** `main` is checked out in the TEST clone with an uncommitted edit of `README.md`, and the merge of `export-csv` does not touch `README.md`
- **THEN** the clone's files are those of the new `main`, and the edit of `README.md` is still there, uncommitted

#### Scenario: Uncommitted work in the way
- **WHEN** the clone, on `main`, holds an uncommitted edit of `app/models/task.rb`, which `export-csv` changes too
- **THEN** the merge fails with the reason `uncommitted` and git's message naming the file, and `main` and the edit are unchanged

#### Scenario: Another change's branch
- **WHEN** the target branch is `add-tags`, which is checked out in the workspace of the change `add-tags`
- **THEN** the merge fails with the reason `target_in_use`, and that workspace is unchanged

### Requirement: Failed merges change nothing
A failed merge SHALL leave every branch and every working copy as it was. When the changes conflict, the worker SHALL report the reason `conflict` with the files that conflict. When the target branch or the change's branch does not exist in the clone, it SHALL report `target_missing` or `branch_missing`. When the target branch moves while the worker merges, the worker SHALL start the merge over.

#### Scenario: Conflict
- **WHEN** `export-csv` and `main` both changed the same lines of `app/models/task.rb` since the branch was cut
- **THEN** the merge fails with the reason `conflict` and the file `app/models/task.rb`, and `main`, its files and `export-csv` are unchanged

#### Scenario: Conflict in the middle of a rebase
- **WHEN** the third of five commits of `export-csv` conflicts with `main`, and the strategy is `rebase`
- **THEN** the merge fails with the reason `conflict`, the files and the commit that conflicts, and `main` has none of the five commits

#### Scenario: Unknown target branch
- **WHEN** the target branch is `relase`, which does not exist in the clone
- **THEN** the merge fails with the reason `target_missing`, and no branch `relase` is created

#### Scenario: Someone commits meanwhile
- **WHEN** a person commits on `main` after the worker has prepared the merge and before it moves `main`
- **THEN** the worker prepares the merge again from the new `main`, and the person's commit is kept

### Requirement: Check before merging
Before it merges by any strategy, the worker SHALL check whether the change's branch as a whole would change anything in the target branch. When it would not, the worker SHALL add no commit, SHALL leave the target branch where it is, and SHALL finish the merge as done without a commit. The check SHALL change no branch and no file. A conflict found by the check alone SHALL NOT fail a merge that its strategy can do without one.

#### Scenario: Squashed by hand before
- **WHEN** two commits of `export-csv` change the same line one after the other, a person has squashed the branch into `main` by hand, and the strategy is `rebase`
- **THEN** `main` is unchanged, and the merge is done without a commit

#### Scenario: Commits that cancel out
- **WHEN** the second of two commits of `export-csv` takes back what the first one did, whether or not `main` has moved on since
- **THEN** by every strategy, `main` is unchanged, and the merge is done without a commit

#### Scenario: First commit already there
- **WHEN** two commits of `export-csv` change the same line one after the other, `main` has only the first, picked by hand, and the strategy is `rebase`
- **THEN** `main` has one new commit, the second

#### Scenario: Conflict
- **WHEN** `export-csv` and `main` both changed the same line since the branch was cut
- **THEN** by every strategy, the merge fails with the reason `conflict`, no commit is added, the files in the clone are unchanged, and no merge or rebase is left unfinished there

### Requirement: Requests of several changes
An agent can be on several changes (spec `change-requests`, "Agent of a change"). The worker SHALL run each request in the workspace of the request's own change and in the session of the agent's stint on that change, whatever change its earlier requests were on. Moving to another change SHALL add no note to the run.

#### Scenario: Back to the first change
- **WHEN** Fish's worker ran the explore request of `export-csv`, which Fish finished with questions, then ran the explore request of `add-tags`, and then takes the reply request of `export-csv`
- **THEN** `claude -p` is started in the workspace of `export-csv` with `--resume` and the session of Fish's stint on `export-csv`, and its prompt holds neither the "interrupted" note nor the "context lost" note

#### Scenario: A new change between two others
- **WHEN** Fish's worker finished a request of `export-csv`, and its next take returns the explore request of `rename-labels`, which had no agent
- **THEN** the worker creates the workspace of `rename-labels` and starts `claude -p` there with `--session-id` and the session of Fish's new stint

### Requirement: Clones named in the lease
Every time the worker leases its agent, at its start and after a lease ended, it SHALL name the short names of the projects that have a clone in its runner's configuration (spec `agent-runners`, "Clones of a lease"). A clone registered while the worker runs SHALL be named from its next lease on.

#### Scenario: Lease at start
- **WHEN** the runner "laptop" has clones of TEST and MNT in `runners.yml`, and a user starts `bin/goalner-worker Fish`
- **THEN** the lease request names the clones TEST and MNT

#### Scenario: Lease again
- **WHEN** Fish's lease lapsed while the machine slept, and the worker leases Fish again
- **THEN** the new lease request names the same clones

### Requirement: Check-ins during the attach hook
While the attach hook runs (requirement "Attach to a workspace"), the worker SHALL take a request in the change's project every 5 seconds. When the take returns no request or another request, the worker SHALL stop the hook as it stops a run (requirement "Heartbeat and stopping a run"), and then wait or run that request. When it is answered with HTTP 401, the worker SHALL lease the agent again and let the hook go on. When the take fails in any other way, the hook SHALL go on.

#### Scenario: Slow hook
- **WHEN** the attach hook of `export-csv` runs for two minutes before Fish's run of its implement request
- **THEN** Fish is listed as online all along, and as working on `export-csv`

#### Scenario: Cancelled during the hook
- **WHEN** a member cancels the implement request of `export-csv` while its attach hook runs
- **THEN** within 5 seconds the worker stops the hook, starts no Claude Code process for the request, and waits for the next request

### Requirement: Context readings from the run
After each model turn of a run's own conversation, the worker SHALL take a reading of the run's context (spec `context-usage`, "Context readings"): the turn's time and model, the provider, the effort the run reports, the tokens of the turn's input, cache writes and cache reads, and the model's window once known. Turns of subagents SHALL be left out. A turn reported in several messages SHALL give one reading.

#### Scenario: Turn of the run
- **WHEN** a run of Fish's worker gets a turn of `claude-opus-5-5` with 2 input tokens, 281 cache-creation tokens and 276,528 cache-read tokens
- **THEN** the worker takes a reading of 276,811 tokens for `claude-opus-5-5`, provider `anthropic`

#### Scenario: Subagent turn
- **WHEN** a subagent the run started gets a turn of 30,000 tokens
- **THEN** the worker takes no reading for it

#### Scenario: Turn in several messages
- **WHEN** a turn's text and two tool calls come as three messages of the same turn
- **THEN** the worker takes one reading for the turn

### Requirement: Window of a model
The worker SHALL learn a model's window from the end of a run, and SHALL give it to every later reading of that model while it keeps running. When the run's last reading had no window and the run's end names one, the worker SHALL send that reading again with the window and the time of the run's end.

#### Scenario: First run of a model
- **WHEN** the first run of Fish's worker takes readings of `claude-opus-5-5` with no window, and the run ends saying the model's window is 1,000,000
- **THEN** the worker sends the run's last reading again with the window 1,000,000

#### Scenario: Later run
- **WHEN** Fish's worker, which learned that window, runs the next request
- **THEN** every reading of `claude-opus-5-5` in that run has the window 1,000,000

### Requirement: Send context readings
Besides the lines and results that requirement "Send the output to Goalner" lists, the worker SHALL send its readings with the batches of the request it works on (spec `context-usage`, "Send context readings"), at most 100 per batch, without printing them. While Goalner cannot be reached, it SHALL keep up to 1,000 unsent readings, dropping the oldest beyond that and never dropping lines or results for them.

#### Scenario: Readings with the output
- **WHEN** Fish's worker runs the implement request of `export-csv`, and the run has five turns
- **THEN** the request in Goalner has five readings, and the terminal shows no reading

#### Scenario: Goalner unreachable for a while
- **WHEN** Goalner cannot be reached for a minute while Fish's worker runs a request
- **THEN** the readings of that minute reach the request once Goalner answers again

### Requirement: Workspaces that cannot be removed
A workspace that is kept, or whose detach hook failed, SHALL be tried again when a worker starts, and SHALL NOT be tried or reported in every round.

#### Scenario: Kept
- **WHEN** the workspace of the archived change `fix-login` was kept because of an uncommitted file, and Fish's worker waits for requests
- **THEN** the worker prints nothing more about it, and tries it again when it is next started

### Requirement: Workspaces in use are not removed
No worker SHALL remove a workspace while a worker on the same machine works in it, its attach hook included. It SHALL be removed in a later round. On one machine, one worker of a runner at a time SHALL remove workspaces.

#### Scenario: Archived during a run
- **WHEN** a member archives `export-csv` while Fish's run works in its workspace, and Heron's worker waits for requests on the same machine
- **THEN** the workspace stays until Fish's worker has stopped the run, and is then removed once

### Requirement: Resolving conflicts in a run
The worker's instructions SHALL tell the agent how to resolve the conflict of a failed merge when people ask for it with "Resolve conflicts". It SHALL bring the merge's target branch into the change's branch: by a merge for the strategies `squash` and `merge`, by rebasing the change's branch for `rebase`. It SHALL then commit and say in its comment how it resolved each file, or ask when it cannot tell which side is right. It SHALL leave the target branch as it is.

#### Scenario: Squash or merge
- **WHEN** the merge of `export-csv` into `main` by `squash` failed with a conflict in `app/models/task.rb`, a member chooses "Resolve conflicts", and Fish finishes the reply request as done, before the merge that follows has started
- **THEN** the branch `export-csv` holds a merge of `main` with the conflict resolved, `main` is unchanged, and Fish's comment says how `app/models/task.rb` was resolved

#### Scenario: Rebase
- **WHEN** the same merge was asked for with the strategy `rebase`
- **THEN** the commits of `export-csv` are on top of `main`, with no merge commit, and `main` is unchanged

#### Scenario: Merged afterwards
- **WHEN** the merge that follows is then done, and `main` has not moved since
- **THEN** it is done without a conflict

### Requirement: Implement in a new conversation
The first run of an implement request SHALL create the new session that its take gave (spec `agent-workspaces`, "Session of a stint"), so that it holds nothing of the conversation before. Its prompt SHALL begin with `/openspec-apply-change <change name>`, followed by the worker's instructions and the request. A run that continues the request SHALL resume that session, and its prompt SHALL NOT hold the command again.

#### Scenario: Implement after exploring
- **WHEN** Fish's worker ran the explore request of `export-csv`, and then runs its implement request
- **THEN** `claude -p` is started with `--session-id` and the new session id, its prompt begins with `/openspec-apply-change export-csv` and holds the worker's instructions and the request, and it holds no "context lost" note

#### Scenario: Agent's own instructions
- **WHEN** Fish has the instructions "Keep commits small.", and its worker runs the implement request of `export-csv`
- **THEN** the run gets those instructions in its system prompt, as every other run does

#### Scenario: Interrupted implementing
- **WHEN** the worker was stopped during the run of the implement request of `export-csv`, after its transcript was written, and starts again for Fish
- **THEN** the worker continues the implement request's session with `--resume` and the "interrupted" note, and the prompt does not hold `/openspec-apply-change`

#### Scenario: Other steps
- **WHEN** Fish's worker runs the explore, propose, reply or archive request of `export-csv`
- **THEN** its prompt does not begin with `/openspec-apply-change`

#### Scenario: Reply after implementing
- **WHEN** Fish's worker ran the implement request of `export-csv`, and then runs its reply request
- **THEN** `claude -p` is started with `--resume` and the session id of the implement request

### Requirement: Discard workspaces of reset changes
When it starts, and before each round of takes while it waits, the worker SHALL list its runner's workspaces to discard (spec `agent-workspaces`, "Discarding a workspace"). For each one it SHALL run the detach hook as for a finished workspace, remove the worktree with any uncommitted and untracked files, delete the local branch with its commits, and then confirm the discard. A failing detach hook SHALL be printed and SHALL NOT stop the discard. Branches on a remote SHALL stay.

#### Scenario: Reset change
- **WHEN** a member resets `export-csv`, whose worktree on "laptop" holds commits and an uncommitted file, and Fish's worker on "laptop" is waiting for requests
- **THEN** within seconds the detach hook has run, the worktree and the branch `export-csv` are gone, and the change has no workspace

#### Scenario: Explored again
- **WHEN** a member then asks for an explore request on `export-csv`, and Fish's worker takes it
- **THEN** a new worktree is created on a new branch `export-csv` cut from `main`, and Claude Code starts with a new session id and without the "context lost", "files lost" and "restarted" notes

#### Scenario: Worker was stopped
- **WHEN** `export-csv` is reset while no worker of "laptop" runs, and Fish's worker then starts there
- **THEN** the worker discards the workspace before it takes a request

#### Scenario: Detach hook fails
- **WHEN** `bin/goalner-detach` of the discarded workspace exits with status 1
- **THEN** the worker prints the end of its output, and removes the worktree and the branch all the same

#### Scenario: Files already gone
- **WHEN** the path of the workspace to discard no longer exists, and its branch does
- **THEN** the worker deletes the branch and confirms the discard

### Requirement: No discard under a running step
The worker SHALL NOT discard a workspace while a worker on the same machine is still working in it, its run or attach hook being stopped included. It SHALL try again in a later round.

#### Scenario: Reset during a run
- **WHEN** Fish's run works in the workspace of `export-csv`, a member resets `export-csv`, and Heron's worker of the same runner is waiting for requests
- **THEN** Fish's worker stops the run within 5 seconds of the reset as for a cancelled request, and the worktree is removed only after the run has ended

### Requirement: Discard that cannot be done
When the worktree or the branch cannot be removed, because the path holds something other than a worktree of the project's clone, the branch is checked out in another working copy, or git fails, the worker SHALL leave what it could not remove, SHALL NOT confirm the discard, and SHALL print the reason once for each worker start. It SHALL try again in later rounds, and SHALL go on taking requests of other changes.

#### Scenario: Branch checked out by a person
- **WHEN** a person has checked out the branch `export-csv` in the project's clone, and `export-csv` is reset
- **THEN** the branch and the person's working copy stay, the worker prints why, and the change stays held

#### Scenario: Branch free again
- **WHEN** that person then checks out `main` in the clone
- **THEN** the worker deletes the branch in a later round and confirms the discard

### Requirement: Outcome of resolving conflicts in a run
The worker's instructions SHALL tell the agent that Goalner merges by itself once it has resolved the conflicts and finished the request as done (spec `change-merges`, "Resolve the conflicts of a merge"). They SHALL tell it to finish the request as failed when its resolution does not pass the tests and it cannot fix that, and to leave the branch as it was before resolving when it asks.

#### Scenario: Questions
- **WHEN** Fish cannot tell which side of `app/models/task.rb` is right
- **THEN** Fish finishes the request as done with its questions, and the branch `export-csv` is at the commit it was at before, with no unfinished merge or rebase

#### Scenario: Tests fail
- **WHEN** Fish has resolved the conflict, and the tests fail in a way that Fish cannot fix
- **THEN** Fish finishes the request as failed, and `main` is unchanged

### Requirement: Conflicts resolved only when asked with the button
The worker's instructions SHALL tell the agent to resolve the conflicts of a merge only in the reply request that the change's waiting merge waits for (spec `change-merges`, "Resolve the conflicts of a merge"). For any other comment on a change whose latest merge failed with a conflict, they SHALL tell it to answer, to leave the conflicts as they are, and to say that "Resolve conflicts" on the change page starts resolving them.

#### Scenario: Questions answered
- **WHEN** Fish asked which side of `app/models/task.rb` is right, the merge failed with the conflict again, and a member answers "Ours." in the thread
- **THEN** Fish's reply says that "Resolve conflicts" starts resolving, and the branch `export-csv` still conflicts with `main`

#### Scenario: Button pressed after the answer
- **WHEN** the member then chooses "Resolve conflicts"
- **THEN** Fish resolves `app/models/task.rb` as the member answered

### Requirement: Effort of a run
The worker SHALL start every run of a request that has an effort (spec `change-effort`, "Effort of a step") with that effort, which SHALL win over an effort set in the worker's environment. It SHALL start the runs of a request with Auto without naming an effort.

#### Scenario: High
- **WHEN** Fish's worker runs the explore request of `export-csv`, which has the effort `high`
- **THEN** the run is started with `--effort high`, whether it creates the session or continues it

#### Scenario: Auto
- **WHEN** the request has no effort
- **THEN** the run is started without `--effort`, and its environment is otherwise the same

#### Scenario: Effort in the environment
- **WHEN** the worker's environment holds `CLAUDE_CODE_EFFORT_LEVEL=low`, and the request has the effort `max`
- **THEN** the run is started with `--effort max`, and its environment does not hold `CLAUDE_CODE_EFFORT_LEVEL`

#### Scenario: Worker started again
- **WHEN** the worker stops while it works on a request with the effort `high`, and is started again
- **THEN** it continues the request with `--effort high`

### Requirement: Request with another effort during a run
A take during a run that returns the same request with another effort than the run was started with SHALL count as a take that returns another request (requirement "Heartbeat and stopping a run"): the worker SHALL stop the run. It SHALL then continue the request as in requirement "Continue a step with another effort".

#### Scenario: Restarted by a person
- **WHEN** a member restarts the implement request of `export-csv` with the effort `max` while Fish's run works on it with Auto
- **THEN** within 5 seconds the worker starts stopping the run

#### Scenario: Effort changed without a restart
- **WHEN** a member sets another effort on `export-csv` while Fish's run works on its request, and does not restart the step
- **THEN** the run goes on

### Requirement: Continue a step with another effort
After stopping a run because its request has another effort, the worker SHALL take a request again. When it gets the same request, it SHALL continue it at once in the same session and workspace, with the new effort and a note that a person restarted the step with another effort and that the agent should carry on rather than start over. This SHALL NOT count as a run that left the request unfinished.

#### Scenario: Same session
- **WHEN** the worker stopped Fish's run because the implement request of `export-csv` now has the effort `max`, and a take returns that request
- **THEN** the worker resumes the same session with `--effort max` and the note

#### Scenario: Finished while stopping
- **WHEN** Fish finishes the request while the worker is stopping its run for another effort
- **THEN** the worker does not run that request again

#### Scenario: Restarted between two runs
- **WHEN** a run ended without finishing its request, the worker is waiting a minute before continuing it, and a member restarts the step with another effort
- **THEN** the worker continues the request with the new effort without waiting out the minute
