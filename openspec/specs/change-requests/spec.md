# change-requests Specification

## Purpose

Lets people ask for the next step of a change in Goalner, and lets a pool of agents take those steps, one agent per change from its first step until a person archives the change, after its specs are archived and its branch is merged, so that no step has to be started from a terminal and the agent that asked a question gets its answer. An agent whose context fills up stops, and the change waits for people.

## Requirements

### Requirement: Requests for the steps of a change
A request SHALL ask for one step of a change, of the kind explore, propose, implement, archive or reply. Its state SHALL be waiting, taken, done, failed or cancelled; a request that is waiting or taken is open. A change SHALL have at most one open request. Goalner SHALL record who asked for each request and when, who took it and when, and who finished or cancelled it and when.

#### Scenario: One open request
- **WHEN** `export-csv` has a waiting explore request and a member asks for a propose request on it
- **THEN** the response is HTTP 422 with a validation error, and `export-csv` still has only the explore request

#### Scenario: Request after a finished one
- **WHEN** agent Fish finished the explore request of `export-csv`, and a member asks for a propose request on it
- **THEN** `export-csv` has a waiting propose request, and the explore request stays done

### Requirement: Ask for a step
Members SHALL be able to ask for an explore, propose, implement or archive request on an open change in any phase, optionally with a comment of 1 to 10,000 characters. The comment SHALL be posted on the change as the member's comment and SHALL NOT create a reply request (requirement "Reply requests"). The response SHALL be HTTP 201 with the request, which is waiting. When the change's open request is a reply request that is waiting, asking for another step SHALL cancel the reply request and create the new one. Asking for a step on a change with any other open request, or on an archived change, SHALL be refused with a validation error and SHALL change nothing. Asking for a reply request SHALL be refused with a validation error on the kind.

#### Scenario: Start exploring
- **WHEN** a member asks for an explore request on `export-csv`, which is in Idea and has no open request
- **THEN** the response is HTTP 201 with a waiting explore request asked for by the member, and `export-csv` is still in Idea

#### Scenario: With a comment
- **WHEN** a member asks for an implement request on `export-csv` with the comment "Start with the API."
- **THEN** the comment is posted on `export-csv` by the member, and the change's only open request is the waiting implement request

#### Scenario: Replacing a reply request
- **WHEN** a member's comment on `export-csv` created a reply request that is still waiting, and the member then asks for an implement request
- **THEN** the reply request is cancelled, and `export-csv` has a waiting implement request

#### Scenario: Taken request
- **WHEN** agent Fish has taken the reply request of `export-csv`, and a member asks for an implement request
- **THEN** the response is HTTP 422 with a validation error, and Fish's request stays taken

#### Scenario: Archived change
- **WHEN** a member asks for an explore request on the archived change `fix-login`
- **THEN** the response is HTTP 422 with a validation error, and no request is created

#### Scenario: Reply asked for directly
- **WHEN** a member asks for a request of the kind reply
- **THEN** the response is HTTP 422 with a validation error on the kind, and no request is created

### Requirement: Agent of a change
A change SHALL have at most one agent (spec `agents`), which is either picked or on the change. Members SHALL be able to pick an agent of the project for an open change when creating it (spec `changes`, "Create a change") or later, and to clear the pick so that the change is for any free agent, while no agent is on the change. Picking SHALL NOT ask for any step, and the idea SHALL stay editable while the change is in Idea. An agent SHALL be on a change from when it takes the change's first request (requirement "Take a request") until the change is archived or the agent is released (requirement "Release an agent"). An agent SHALL be able to be on any number of open changes at once, in one project or several, and SHALL work on one request at a time (requirement "Request in progress"). Picking someone who is not an agent member of the project, or a deleted agent, and changing the pick while an agent is on the change, SHALL be refused with a validation error and SHALL change nothing.

#### Scenario: Pick when creating
- **WHEN** a member creates `add-tags` with the idea "Tags on tasks." and picks agent Fish, and Fish is free and takes a request of TEST
- **THEN** `add-tags` is in Idea with Fish picked, its idea can still be edited, and Fish's take returns no request

#### Scenario: Move to another agent
- **WHEN** `add-tags` has Fish picked and a waiting explore request, and a member picks Heron instead
- **THEN** `add-tags` has Heron picked, and Fish's next take does not return its request

#### Scenario: Back to any free agent
- **WHEN** a member clears the pick of `add-tags`, which has Fish picked
- **THEN** `add-tags` has no agent, and its waiting request is in the shared pool

#### Scenario: Agent on the change
- **WHEN** Fish is on `export-csv`, and a member picks Heron for `export-csv`
- **THEN** the response is HTTP 422 with a validation error, and Fish stays on `export-csv`

#### Scenario: Not an agent
- **WHEN** a member picks the person Bob as the agent of `add-tags`
- **THEN** the response is HTTP 422 with a validation error on the agent, and `add-tags` is unchanged

#### Scenario: On two changes
- **WHEN** Fish is on `export-csv`, which waits for people, and takes the explore request of `add-tags`, which had no agent
- **THEN** Fish is on `export-csv` and on `add-tags`, and the next request asked for on either goes to Fish

### Requirement: Release an agent
Members SHALL be able to release the agent of an open change. Releasing SHALL cancel the change's taken request, if it has one, end its block (requirement "Full context"), and leave the change with no agent, so that its waiting request, if it has one, is in the shared pool. Releasing a change with no agent SHALL leave it as it is.

#### Scenario: Release while waiting for people
- **WHEN** Fish is on `export-csv`, which has no open request, and a member releases Fish
- **THEN** `export-csv` has no agent, Fish is free, and the next request asked for on `export-csv` goes to the shared pool

#### Scenario: Release during a step
- **WHEN** Fish has taken the implement request of `export-csv`, and a member releases Fish
- **THEN** the implement request is cancelled by the member, `export-csv` has no agent, and Fish's next take does not return the request

### Requirement: Full context
An agent SHALL be able to report that its context is full. When the agent has a request in progress (requirement "Request in progress") on a change of the project, Goalner SHALL block that change, record the block in the change's history (spec `changes`, "Change history"), and answer that the agent is blocked; the request SHALL stay taken. When the request the agent took in the project is on a change blocked already, Goalner SHALL answer that the agent is blocked and change nothing. Otherwise Goalner SHALL answer that the agent is not blocked and change nothing. A blocked change SHALL give its agent no request (requirement "Take a request") until a member releases the agent (requirement "Release an agent"), a person restarts exploring on it (requirement "Restart exploring"), or the change is archived. A block SHALL hold only its change: the agent's other changes, the changes picked for it and the shared pool SHALL stay open to it. Only agents SHALL report a full context; a person's report SHALL be refused with HTTP 403.

#### Scenario: Full during a step
- **WHEN** Fish is on `export-csv` with its implement request taken, and Fish reports that its context is full
- **THEN** the answer says Fish is blocked, `export-csv` is blocked and waiting for people, its history lists the block, and its implement request is still taken by Fish

#### Scenario: Full while free
- **WHEN** Heron is on no change and reports that its context is full
- **THEN** the answer says Heron is not blocked, and nothing changes

#### Scenario: Full again
- **WHEN** `export-csv` is blocked with its implement request taken by Fish, and Fish reports again that its context is full
- **THEN** the answer says Fish is blocked, and the history of `export-csv` lists the block once

#### Scenario: Full with no step in progress
- **WHEN** Fish is on `export-csv`, which has no open request, and Fish reports that its context is full
- **THEN** the answer says Fish is not blocked, and `export-csv` is not blocked

#### Scenario: Only the change of the step
- **WHEN** Fish is on `export-csv` and on `add-tags`, has taken the implement request of `export-csv`, and reports that its context is full
- **THEN** `export-csv` is blocked, and `add-tags` is not

#### Scenario: Other changes go on
- **WHEN** `export-csv` is blocked with its implement request taken by Fish, Fish is also on `add-tags`, which has a waiting reply request, and Fish takes a request
- **THEN** Fish gets the reply request of `add-tags`, and `export-csv` stays blocked with its implement request taken by Fish

#### Scenario: Release after a block
- **WHEN** `export-csv` is blocked with Fish on it, a member releases Fish and asks for an implement request, and agent Heron, free, takes a request
- **THEN** Heron gets the implement request and is on `export-csv`, which is no longer blocked

#### Scenario: Restart after a block
- **WHEN** `export-csv` is in Exploring and blocked with Fish on it, and a member changes its idea
- **THEN** `export-csv` is no longer blocked, and Fish's next take returns its new explore request

### Requirement: Reply requests
When a person, as opposed to an agent (spec `agents`), comments on an open change that is not in Idea and has no open request, Goalner SHALL create a reply request on the change, asked for by that person. A comment by an agent, a comment on a change in Idea, a comment on a change with an open request, and a comment posted while asking for a step SHALL NOT create a request; a person's comment posted while a request is taken is answered when that request finishes (requirement "Finish a request").

#### Scenario: Answer to an agent's questions
- **WHEN** agent Fish finished the explore request of `export-csv` with questions, and a member replies "No archived tasks." on `export-csv`
- **THEN** `export-csv` has a waiting reply request asked for by the member

#### Scenario: Agent's comment
- **WHEN** Fish comments on `export-csv`, which is in Exploring and has no open request
- **THEN** no request is created

#### Scenario: Comment in Idea
- **WHEN** a member comments on `fix-login`, which is in Idea
- **THEN** no request is created

#### Scenario: Comment while a request is taken
- **WHEN** Fish has taken the implement request of `export-csv` and a member comments on `export-csv`
- **THEN** no request is created yet, and the implement request stays taken by Fish

### Requirement: Take a request
Only agents SHALL take requests; a person's attempt SHALL be refused with HTTP 403 and SHALL change nothing. An agent SHALL be able to take a request of a project with one call, which SHALL return the first of these that exists:
1. the agent's request in progress (requirement "Request in progress"), when it is a request of the project;
2. when the agent has no request in progress: the oldest waiting request of an open change of the project that the agent is on;
3. when the agent has no request in progress and no own request comes first (requirement "Own changes first"): the oldest waiting request of a change of the project that has the agent picked;
4. on the same condition: the oldest waiting request of a change of the project with no agent.

A request found in steps 2 to 4 SHALL be marked as taken by the agent, and in steps 3 and 4 the agent SHALL be on its change from then on. A request of a change that another agent is on or has picked SHALL never be returned, and no request of a blocked change (requirement "Full context") SHALL be returned at all. A request of a change whose workspace is active (spec `agent-workspaces`) SHALL be returned only to a take made with a run token of the runner that holds the workspace (spec `agent-runners`, "Run tokens"), and SHALL never be returned to any other take. When no request is found, the response SHALL be HTTP 200 and SHALL say that there is no request, so that an agent cannot mistake it for a taken one. Two calls SHALL never take the same request. The returned request SHALL name its change, the change's phase and base branch (spec `changes`, "Base branch of a change"), the session of the agent's stint on it (spec `agent-workspaces`, "Session of a stint"), and the change's workspace, or `null` (spec `agent-workspaces`, "Workspace in change responses"). Taking an explore request SHALL move a change in Idea to Exploring, and taking an implement request SHALL move its change to Implementing, each recorded in the change's history as a move by the agent (spec `changes`, "Change history").

#### Scenario: Oldest in the shared pool
- **WHEN** TEST has waiting explore requests on `fix-login`, asked for yesterday, and on `export-csv`, asked for today, neither with an agent, and agent Fish, on no change, takes a request
- **THEN** Fish gets the explore request of `fix-login`, now taken by Fish, Fish is on `fix-login`, `fix-login` is in Exploring, and the request on `export-csv` is still waiting

#### Scenario: Nothing waiting
- **WHEN** Fish takes a request of TEST, which has no waiting request and none taken by Fish
- **THEN** the response is HTTP 200 and holds no request

#### Scenario: Resume
- **WHEN** Fish took the implement request of `export-csv` and has not finished it, and Fish takes a request again
- **THEN** Fish gets the implement request of `export-csv` again

#### Scenario: Busy agent
- **WHEN** Fish took the implement request of `export-csv` and has not finished it, `rename-labels`, with no agent, has a waiting explore request, and Fish takes a request
- **THEN** Fish gets the implement request of `export-csv`, and the request on `rename-labels` stays waiting

#### Scenario: One request at a time
- **WHEN** Fish took the implement request of `export-csv` and has not finished it, Fish is also on `add-tags`, which has a waiting reply request, and Fish takes a request
- **THEN** Fish gets the implement request of `export-csv`, and the reply request of `add-tags` stays waiting

#### Scenario: Step in progress in another project
- **WHEN** Fish took the implement request of `sync-docs` in OPS and has not finished it, TEST has a waiting request on a change with no agent, and Fish takes a request of TEST
- **THEN** Fish gets no request, and the request in TEST stays waiting

#### Scenario: Reply goes to the change's agent
- **WHEN** Fish is on `export-csv`, which has a waiting reply request, Heron is free, and Heron takes a request and then Fish does
- **THEN** Heron gets no request, and Fish gets the reply request

#### Scenario: Free while waiting for people
- **WHEN** Fish is on `export-csv`, which has no open request, and `rename-labels`, with no agent, has a waiting explore request, and Fish takes a request
- **THEN** Fish gets the explore request of `rename-labels`, and Fish is on `export-csv` and on `rename-labels`

#### Scenario: Back to the first change
- **WHEN** Fish is on `export-csv`, which waits for people, and on `add-tags`, which waits for the Archive button, `rename-labels`, with no agent, has had a waiting explore request since yesterday, a member answers on `export-csv` today, and Fish takes a request
- **THEN** Fish gets the reply request of `export-csv`, and the request on `rename-labels` stays waiting

#### Scenario: Oldest of its own first
- **WHEN** Fish has no request in progress, and is on `export-csv`, whose reply request was asked for at 14:10, and on `add-tags`, whose implement request was asked for at 14:05, and Fish takes a request
- **THEN** Fish gets the implement request of `add-tags`

#### Scenario: Own queue first
- **WHEN** Fish is free, `add-tags` has Fish picked and a waiting explore request asked for today, and `rename-labels` has no agent and a waiting explore request asked for yesterday, and Fish takes a request
- **THEN** Fish gets the request of `add-tags`, and Fish is on `add-tags`

#### Scenario: Picked while on another change
- **WHEN** Fish is on `export-csv`, which has no open request, and `add-tags` has Fish picked and a waiting explore request, and Fish takes a request
- **THEN** Fish gets the request of `add-tags`, and Fish is on `export-csv` and on `add-tags`

#### Scenario: Picked for another agent
- **WHEN** `add-tags` has Fish picked and a waiting explore request, no other request is waiting, and Heron, free, takes a request
- **THEN** Heron gets no request

#### Scenario: Two agents at once
- **WHEN** agents Fish and Heron, both free, take a request of TEST at the same moment, and exactly one request is waiting, on a change with no agent
- **THEN** one of them gets it and is on its change, and the other gets a response that holds no request

#### Scenario: Implement moves the phase
- **WHEN** Fish takes the waiting implement request of `export-csv`, which is in Proposed and has Fish on it
- **THEN** `export-csv` is in Implementing, and its history lists Fish's move to Implementing

#### Scenario: A person takes
- **WHEN** a member takes a request of TEST, which has a waiting request
- **THEN** the response is HTTP 403, and the request stays waiting

#### Scenario: Blocked change
- **WHEN** Fish's change `export-csv` is blocked with its implement request taken by Fish, no other request is waiting, and Fish takes a request
- **THEN** Fish gets no request, and the implement request stays taken

#### Scenario: Workspace on another runner
- **WHEN** `export-csv` has no agent, a waiting implement request and an active workspace on Bob's runner "laptop", and agent Heron, free and leased to "desktop", takes a request with its run token
- **THEN** Heron gets no request, and the implement request stays waiting

#### Scenario: Token that is not a run token
- **WHEN** Fish is on `export-csv`, whose workspace is active on "laptop", `export-csv` has a waiting reply request, and Fish takes a request with a token that Bob issued for it
- **THEN** Fish gets no request, and the reply request stays waiting

#### Scenario: Base branch, session and workspace
- **WHEN** Fish, leased to "laptop", takes the reply request of `export-csv`, whose base branch is `main` and whose workspace is active on "laptop"
- **THEN** the returned request names `export-csv`, its phase, the base branch `main`, the session of Fish's stint and the workspace on "laptop"

### Requirement: Finish a request
The agent that took a request SHALL be able to finish it as done or failed, with a comment of 1 to 10,000 characters that SHALL be posted on the change as the agent's comment. Finishing SHALL be refused with a validation error, changing nothing, when the request is not taken, was taken by someone else, or comes without a comment. Finishing an archive request as done SHALL leave the change open, with its agent on it and its specs archived (spec `changes`, "Specs of a change archived"). When a person commented on the change after the request was taken, finishing SHALL create a reply request asked for by the author of the newest such comment.

#### Scenario: Questions
- **WHEN** agent Fish finishes the explore request of `export-csv` as done with the comment "Two questions before I write the proposal: …"
- **THEN** the request is done, the comment is posted on `export-csv` by Fish, and `export-csv` is waiting for people

#### Scenario: Failed
- **WHEN** Fish finishes the implement request of `export-csv` as failed with the comment "The system tests fail on the CSV download."
- **THEN** the request is failed, and the comment is posted on `export-csv` by Fish

#### Scenario: Comment while working
- **WHEN** Fish took the implement request of `export-csv` at 14:05, a member commented "Also handle empty files." at 14:20, and Fish finishes the request as done at 15:00
- **THEN** Fish's comment is posted, and `export-csv` has a waiting reply request asked for by the member

#### Scenario: Archive
- **WHEN** Fish finishes the archive request of `export-csv` as done with the comment "Archived the OpenSpec change and synced its specs."
- **THEN** the comment is posted on `export-csv`, `export-csv` is open and waiting for people, its specs are archived, and Fish is still on it

#### Scenario: Cancelled meanwhile
- **WHEN** a member cancelled the request that Fish took, and Fish then finishes it
- **THEN** the response is HTTP 422 with a validation error, and no comment is posted

#### Scenario: Someone else's request
- **WHEN** agent Heron finishes the request that Fish took
- **THEN** the response is HTTP 422 with a validation error, and the request stays taken by Fish

#### Scenario: No comment
- **WHEN** Fish finishes its request without a comment
- **THEN** the response is HTTP 422 with a validation error on the comment, and the request stays taken

### Requirement: Cancel a request
Members SHALL be able to cancel an open request of their project. Cancelling a request that is no longer open SHALL leave it as it is. Cancelling SHALL NOT change the change's agent.

#### Scenario: Cancel a waiting request
- **WHEN** a member cancels the waiting explore request of `export-csv`
- **THEN** the request is cancelled by the member, and `export-csv` has no open request

#### Scenario: Cancel a taken request
- **WHEN** a member cancels the implement request of `export-csv` that agent Fish has taken
- **THEN** the request is cancelled, Fish's next take does not return it, and Fish is still on `export-csv`

#### Scenario: Cancel a finished request
- **WHEN** a member cancels a request that Fish finished as done
- **THEN** the request stays done

### Requirement: Check-ins
Every take (requirement "Take a request") SHALL record its time as the agent's last check-in in that project, whether it returns a request or not. An agent SHALL be online in a project while its last check-in there is younger than the online window, and offline otherwise, including when it has never checked in. The online window SHALL be 15 seconds unless the server is configured with another number of seconds. The project's list of agents (spec `agents`) SHALL include, for each agent, its last check-in, whether it is online, the open changes of the project that it is on, and the change of its request in progress (requirement "Request in progress"), if any. That change SHALL be named only when the member belongs to its project.

#### Scenario: Online
- **WHEN** Fish took a request of TEST 5 seconds ago and got none, and a member lists TEST's agents
- **THEN** Fish is listed as online, with that check-in time, no change and no request in progress

#### Scenario: Offline
- **WHEN** Owl's last take in TEST was two hours ago, and a member lists TEST's agents
- **THEN** Owl is listed as offline, with that check-in time

#### Scenario: Default window
- **WHEN** Fish's last take in TEST was 20 seconds ago, with the default online window, and a member lists TEST's agents
- **THEN** Fish is listed as offline, with that check-in time

#### Scenario: Configured window
- **WHEN** the server is configured with an online window of 10 minutes, Fish's last take in TEST was 5 minutes ago, and a member lists TEST's agents
- **THEN** Fish is listed as online

#### Scenario: On a change
- **WHEN** Fish is on `export-csv`, and a member lists TEST's agents
- **THEN** Fish is listed with `export-csv` as the change it is on

#### Scenario: On changes
- **WHEN** Fish is on `export-csv` and on `add-tags`, has taken the implement request of `add-tags`, and a member lists TEST's agents
- **THEN** Fish is listed with `export-csv` and `add-tags` as the changes it is on, and with `add-tags` as the change of its request in progress

#### Scenario: Working in a project the member does not share
- **WHEN** Fish is on `export-csv` of TEST and has taken a request of `sync-docs` in OPS, and Carol, a member of TEST and not of OPS, lists TEST's agents
- **THEN** Fish is listed with `export-csv` as the change it is on, and with a request in progress on a change that is not named

### Requirement: Open request and agent of a change
Change lists and opening a change (spec `changes`) SHALL include the change's open request, with its id, kind, state, who asked for it and when, and who took it and when, or `null` when the change has no open request. They SHALL also include the change's agent, whether it is picked or on the change, and since when the change is blocked, if it is, or `null` when the change has no agent.

#### Scenario: Taken request in the list
- **WHEN** agent Fish has taken the explore request of `export-csv`, and a member lists the open changes
- **THEN** `export-csv` is listed with its explore request, taken by Fish, with the times it was asked for and taken, and with Fish on the change

#### Scenario: No open request
- **WHEN** a member opens `fix-login`, whose only request was cancelled
- **THEN** its open request is `null`

#### Scenario: Picked agent
- **WHEN** a member opens `add-tags`, which has Fish picked
- **THEN** its agent is Fish, picked and not yet on the change

### Requirement: Restart exploring
When a person changes the idea of an open change in Exploring (spec `changes`, "Idea of a change"), Goalner SHALL restart exploring in one step: it SHALL cancel the change's open request, of any kind and whether waiting or taken, as cancelled by that person, record the restart in the change's history, and create a waiting explore request asked for by that person. The change SHALL stay in Exploring.

#### Scenario: Restart during exploring
- **WHEN** agent Fish has taken the explore request of `export-csv`, and a member changes its idea
- **THEN** the explore request is cancelled by the member, `export-csv` has a waiting explore request asked for by the member, and `export-csv` is still in Exploring

#### Scenario: Restart while the proposal is written
- **WHEN** Fish has taken the propose request of `export-csv`, which is still in Exploring, and a member changes its idea
- **THEN** the propose request is cancelled by the member, and `export-csv` has a waiting explore request

#### Scenario: Waiting step replaced
- **WHEN** a member asked for a propose request on `export-csv`, which nobody has taken yet, and a member changes its idea
- **THEN** the propose request is cancelled, and `export-csv` has a waiting explore request

#### Scenario: After the agent's questions
- **WHEN** Fish finished the explore request of `export-csv` with questions, `export-csv` has no open request, and a member changes its idea
- **THEN** `export-csv` has a waiting explore request asked for by the member

#### Scenario: No agent on the change
- **WHEN** `export-csv` is in Exploring with no agent and no open request, and a member changes its idea, and then agent Heron, free, takes a request
- **THEN** Heron gets the explore request of `export-csv`

### Requirement: Agent kept across a restart
When an agent is on the change, a restart of exploring SHALL keep that agent on the change and begin a new stint for it, with a new session (spec `agent-workspaces`, "Session of a stint"). A restart SHALL end the change's block, if it has one (requirement "Full context"). The new explore request SHALL stay the agent's: no other agent's take SHALL return it.

#### Scenario: Same agent, new session
- **WHEN** Fish has taken the explore request of `export-csv` in a session, a member changes its idea, and Fish takes a request
- **THEN** Fish gets the new explore request of `export-csv`, which names a session other than the one before, and Fish is still on `export-csv`

#### Scenario: Kept for the agent
- **WHEN** Fish is on `export-csv`, a member changes its idea, and agent Heron, free, takes a request before Fish does
- **THEN** Heron gets no request, and the explore request of `export-csv` stays waiting for Fish

#### Scenario: Restart of a blocked change
- **WHEN** `export-csv` is in Exploring and blocked with its explore request taken by Fish, and a member changes its idea, and Fish takes a request
- **THEN** `export-csv` is no longer blocked, its earlier explore request is cancelled, and Fish gets the new explore request

### Requirement: Restart mark on a request
An explore request created by a restart of exploring SHALL be marked as a restart, and every other request SHALL NOT be. A taken request (requirement "Take a request") and the request named in a lease (spec `agent-runners`, "Lease an agent") SHALL include this mark.

#### Scenario: Marked on take
- **WHEN** a member changes the idea of `export-csv` while Fish's explore request on it is taken, and Fish takes a request
- **THEN** the returned explore request is marked as a restart

#### Scenario: Marked in a lease
- **WHEN** Fish took the explore request that a restart of `export-csv` created, and Fish's runner leases Fish again before the request is finished
- **THEN** the lease names that request, marked as a restart

#### Scenario: Asked for as usual
- **WHEN** a member asks for an explore request on `add-tags`, which is in Idea, and Fish takes it
- **THEN** the returned request is not marked as a restart

### Requirement: Request in progress
An agent's request in progress SHALL be a request it took and has not finished, on an open change that is not blocked (requirement "Full context"). An agent SHALL have at most one request in progress, across all its projects. Goalner SHALL handle an agent's takes one after another, so that two takes, in one project or in two, never both leave it with a request in progress.

#### Scenario: Two projects at once
- **WHEN** Fish has no request in progress, TEST and OPS each have a waiting request on a change with no agent, and Fish takes a request of TEST and one of OPS at the same moment
- **THEN** one take returns a request, which is Fish's request in progress, and the other returns no request

#### Scenario: Two agents in two projects at once
- **WHEN** Fish and Heron have no request in progress, TEST and OPS each have one waiting request on a change with no agent, and Fish and Heron each take a request of TEST and one of OPS, all at the same moment
- **THEN** each request is taken by exactly one of them, each of them has at most one request in progress, and every take is answered

#### Scenario: Blocked step
- **WHEN** `export-csv` is blocked with its implement request taken by Fish, `rename-labels` has no agent and a waiting explore request, and Fish takes a request
- **THEN** Fish gets the explore request of `rename-labels` and is on both changes, and the implement request of `export-csv` stays taken by Fish

### Requirement: Own changes first
While an agent has no request in progress, a waiting request on an open change it is on SHALL come before every picked and pool request. A take SHALL return no request of a picked change or of the pool while such a request waits on a change of another project. This applies when the take's token reaches that project, a take there with the same token could return the request, and the change is not missing a clone (requirement "Agent without a clone").

#### Scenario: Waiting request in another project
- **WHEN** Fish has no request in progress, is on `sync-docs` of OPS, which has a waiting reply request, TEST has a waiting request on a change with no agent, and Fish's token reaches TEST and OPS
- **THEN** Fish's take in TEST returns no request, and its take in OPS returns the reply request of `sync-docs`

#### Scenario: Project out of reach
- **WHEN** the same holds, but Fish takes with a token that reaches TEST and not OPS
- **THEN** Fish's take in TEST returns the request of TEST's change

#### Scenario: Project without a clone
- **WHEN** the same holds, but Fish's run token belongs to a lease of "laptop", which named a clone of TEST and none of OPS
- **THEN** Fish's take in TEST returns the request of TEST's change, and `sync-docs` is missing a clone

### Requirement: Agent without a clone
An open change SHALL be missing a clone while its agent, picked or on it, has a live lease whose runner named its clones (spec `agent-runners`, "Clones of a lease") and named none of the change's project. Change lists and opening a change (spec `changes`) SHALL name, for each change missing a clone, the runner of that lease. For any other change they SHALL name none.

#### Scenario: On a change without a clone
- **WHEN** Fish is on `sync-docs` of OPS, and Fish's live lease of "laptop" named a clone of TEST only, and a member opens `sync-docs`
- **THEN** the response says that `sync-docs` is missing a clone on "laptop"

#### Scenario: Picked agent
- **WHEN** `add-docs` of OPS has Fish picked, and Fish's live lease of "laptop" named a clone of TEST only
- **THEN** `add-docs` is missing a clone on "laptop"

#### Scenario: Clone registered
- **WHEN** `sync-docs` is missing a clone on "laptop", and "laptop" leases Fish again, naming clones of TEST and OPS
- **THEN** `sync-docs` is no longer missing a clone

#### Scenario: Clones not named
- **WHEN** Fish is on `sync-docs` of OPS, and Fish's live lease of "laptop" was made without naming clones
- **THEN** `sync-docs` is not missing a clone

#### Scenario: Agent not running
- **WHEN** Fish is on `sync-docs` of OPS and has no live lease
- **THEN** `sync-docs` is not missing a clone

### Requirement: Offline after a release
When a runner releases an agent's live lease (spec `agent-runners`, "Renewing and ending a lease"), the agent SHALL be offline in every project from then until its next check-in there, and its last check-in SHALL stay as it was. Releasing a lease that has already ended, and every other end of a lease, SHALL NOT change whether the agent is online.

#### Scenario: Ctrl-C
- **WHEN** Fish took a request of TEST 2 seconds ago, then a user presses Ctrl-C in Fish's worker, which releases its lease, and a member lists TEST's agents
- **THEN** Fish is listed as offline, with that check-in time

#### Scenario: Started again
- **WHEN** Fish's runner released its lease, and Fish's worker then starts again, leases Fish and takes a request of TEST
- **THEN** Fish is listed in TEST as online

#### Scenario: Every project
- **WHEN** Fish is a member of TEST and OPS, checked in to both 2 seconds ago, and its runner releases its lease
- **THEN** Fish is listed as offline in TEST and in OPS

#### Scenario: Lease already ended
- **WHEN** Fish's lease of the runner "laptop" ended when "laptop" leased Fish again, Fish took a request of TEST with the new lease, and "laptop" then releases the ended lease
- **THEN** Fish is listed in TEST as online

### Requirement: Reset ends an agent's time on a change
Besides archiving the change and releasing its agent (requirement "Agent of a change"), a reset (spec `change-reset`, "Agent of a reset change") SHALL end an agent's time on a change. The agent SHALL then be picked for the change, and members SHALL be able to pick another agent or clear the pick.

#### Scenario: Another agent after a reset
- **WHEN** Fish is on `export-csv`, and a member resets `export-csv` and then picks Heron for it
- **THEN** Heron is picked for `export-csv`, and Fish is not on it
