## ADDED Requirements

### Requirement: Send the output to Goalner
The worker SHALL send to Goalner each line it prints in its terminal while it works on a request, as the output of that request (spec `run-logs`, "Send output"): its own events with their times, the output of the attach hook, the run's text, the short line for each tool call, and the run's duration and cost. The lines SHALL be sent exactly as printed, and the worker SHALL send nothing that its terminal does not show. The worker works on a request from taking it, or resuming it after a start, until it leaves it: the request is finished, failed, cancelled or no longer the agent's, or the worker stops. When the worker moves from one request to another, the lines it prints after that SHALL go to the other request. Lines printed while the worker works on no request, such as leasing, waiting for requests and removing workspaces, SHALL only be printed.

The worker SHALL send waiting lines in batches, at most one batch every 2 seconds per request. Sending SHALL NOT hold up a run: while Goalner cannot be reached, the run goes on, and the worker SHALL keep up to 5,000 unsent lines and send them once Goalner answers, dropping the oldest beyond that. A batch Goalner refuses with HTTP 404 SHALL be dropped. When the worker stops, it SHALL try once to send the lines still waiting before it exits.

#### Scenario: Run in the app
- **WHEN** Fish's worker runs the implement request of `export-csv`, and the run reads `app/models/change.rb`
- **THEN** the request's output in Goalner holds the line saying that the session started, the line for the `Read` call with the file's path, and later the line with the run's duration and cost, as the terminal shows them

#### Scenario: Waiting is not sent
- **WHEN** Fish's worker leases Fish and waits for requests
- **THEN** the terminal shows the lease and "Waiting for requests", and no output is sent to Goalner

#### Scenario: Handed another request
- **WHEN** Goalner hands Fish the request of `add-tags` while Fish's worker runs the request of `export-csv`
- **THEN** the line saying that the run stops goes to the request of `export-csv`, and the lines of the next run go to the request of `add-tags`

#### Scenario: Goalner unreachable for a while
- **WHEN** Goalner cannot be reached for a minute while Fish's worker runs a request
- **THEN** the run goes on, and the lines it printed during that minute reach the request's output once Goalner answers again
