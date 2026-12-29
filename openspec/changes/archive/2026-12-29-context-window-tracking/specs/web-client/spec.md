## ADDED Requirements

### Requirement: Context meter on the change page
On the page of an open change whose agent has a current context (spec `context-usage`, "Current context of a change"), the client SHALL show a context meter beside the line of the request and agent: a bar filled to the share of the window the tokens use, and the tokens, the window and the share, such as "277k / 1M · 28%", with the model. Numbers SHALL be short and in the interface language.

#### Scenario: Agent at work
- **WHEN** a member opens the page of `export-csv` while Fish is implementing it, and Fish's latest reading is 277,113 tokens of 1,000,000 with `claude-opus-5-5`
- **THEN** the page shows the meter filled to 28%, with "277k / 1M · 28%" and `claude-opus-5-5`

#### Scenario: No reading yet
- **WHEN** a member opens the page of `export-csv` while Fish has just taken its explore request and no reading has arrived
- **THEN** the page shows no context meter

#### Scenario: Agent released
- **WHEN** a member releases Fish from `export-csv`
- **THEN** the page no longer shows the context meter

### Requirement: Details of the context meter
The context meter SHALL have an accessible name, also its tooltip, that gives the provider, the model, the effort (or that the run reported none), the exact tokens and window, and when the reading was taken. Assistive technology SHALL get it as a meter with its value and range. Without a known window, the meter SHALL show only the tokens, such as "41k tokens", and no bar.

#### Scenario: Tooltip
- **WHEN** a member points at the meter of `export-csv`, whose reading has provider `anthropic`, model `claude-opus-5-5`, no effort, and 277,113 tokens of 1,000,000 taken 2 minutes ago
- **THEN** the tooltip names `anthropic`, `claude-opus-5-5`, that no effort was reported, 277,113 of 1,000,000 tokens and 2 minutes ago

#### Scenario: Window not known
- **WHEN** the current reading of `export-csv` has 41,200 tokens and no window
- **THEN** the meter shows "41k tokens" and no bar

### Requirement: Context meter states
The context meter SHALL use a warning colour from 80% of the window, and SHALL show a full bar in the danger colour with the word "full" while the change is blocked (spec `change-requests`, "Full context"), whatever the share of its last reading. Colours SHALL meet the contrast requirement ("Colour contrast") and SHALL not be the only sign: the share or "full" SHALL be written too.

#### Scenario: Near the limit
- **WHEN** the current reading of `export-csv` is 830,000 tokens of 1,000,000
- **THEN** the meter shows "830k / 1M · 83%" in the warning colour

#### Scenario: Blocked
- **WHEN** Fish's context filled up while implementing `export-csv`, and its last reading was 900,000 tokens of 1,000,000
- **THEN** the meter shows a full bar in the danger colour and says "full"

### Requirement: Context on the changes screen
On the changes screen, the header of an open change whose agent has a current context SHALL show a small bar and the share of the window, such as "28%", with the same tooltip, states and accessible name as the change page's meter. It SHALL be kept up to date with the rest of the screen ("Changes screen kept up to date").

#### Scenario: Two changes at work
- **WHEN** Fish is implementing `export-csv` at 28% of its window, and `add-tags` has no agent
- **THEN** the header of `export-csv` shows the small meter with "28%", and the header of `add-tags` shows none

#### Scenario: Reading changes
- **WHEN** the changes screen is open, and Fish's next reading on `export-csv` is at 35%
- **THEN** the header of `export-csv` shows "35%" after the screen's next refresh, without reloading the page

### Requirement: Context in the history lines
In the thread of a change, the history line of a request that is done or failed SHALL end with the request's context at its end (spec `context-usage`, "Context at the end of a request"), such as "Fish finished implementing · 412k / 1M (41%)". A request with no context SHALL keep its line as it is.

#### Scenario: Finished with a reading
- **WHEN** Fish finished the explore request of `export-csv` at 96,400 tokens of 1,000,000
- **THEN** the history line says "Fish finished exploring · 96k / 1M (10%)"

#### Scenario: Finished before readings
- **WHEN** a member opens a change whose explore request finished before workers sent readings
- **THEN** its history line says "Fish finished exploring", with no context
