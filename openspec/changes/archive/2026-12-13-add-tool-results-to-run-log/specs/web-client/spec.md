## ADDED Requirements

### Requirement: Tool calls in the Log tab
In the Log tab (requirement "Log tab"), the lines of a tool call (spec `run-logs`, "Read output") SHALL form one control that opens and closes the call's result below them (spec `run-logs`, "Read a tool result"), by pointer and by keyboard, and says whether it is open. A result SHALL be shown as text, in a fixed-width font, and SHALL say in text when the call failed or the result was cut. Lines with no call SHALL stay plain lines.

#### Scenario: Open a command's output
- **WHEN** a member clicks the line `→ Bash: bin/rails test` in the output of the implement request of `export-csv`
- **THEN** the test run's output is shown below the line, and clicking the line again hides it

#### Scenario: Keyboard
- **WHEN** a member moves to a tool call's line with the keyboard and presses Enter
- **THEN** the call's result opens, and the line says that it is open

#### Scenario: Call of several lines
- **WHEN** the output holds a Bash call printed on four lines
- **THEN** the four lines form one control, and clicking any of them opens the call's result

#### Scenario: Failed call
- **WHEN** a member opens a Read call of a file that did not exist
- **THEN** the result shows the error, and says in text that the call failed

#### Scenario: Result is text
- **WHEN** a member opens a call whose result holds `<script>alert(1)</script>`
- **THEN** the Log tab shows those characters, and runs nothing

#### Scenario: Output from before tool results
- **WHEN** a member reads the output of a request whose worker sent no call ids
- **THEN** its tool call lines are plain lines that open nothing

### Requirement: Tool result not available
When an opened call has no result, the Log tab SHALL say that the result has not arrived yet while the request is taken, and that no result was kept for the call otherwise. While such a call is open and its request is taken, the tab SHALL ask for the result again whenever it asks for new lines, and show it once it arrives.

#### Scenario: Command still running
- **WHEN** a member opens the call of a test run that is still running
- **THEN** the tab says that the result has not arrived yet, and shows the output within seconds of the worker sending it

#### Scenario: Result dropped
- **WHEN** a member opens a call of a finished request whose result was dropped at the cap
- **THEN** the tab says that no result was kept for this call

### Requirement: Failed calls marked
In the Log tab, the lines of a tool call whose result says it failed (spec `run-logs`, "Read output") SHALL be shown in red, and SHALL say in text that the call failed, before the call is opened. A call that fails while its lines are shown SHALL be marked when the tab next asks for new lines.

#### Scenario: Failed command in red
- **WHEN** the output holds the Bash call `ls /no/such/directory`, which failed
- **THEN** the call's line is shown in red, and says in text that the call failed, without opening it

#### Scenario: Fails while shown
- **WHEN** a member watches the output of a taken request, and a Bash call shown there fails
- **THEN** within seconds of the worker sending its result, the call's line is shown in red
