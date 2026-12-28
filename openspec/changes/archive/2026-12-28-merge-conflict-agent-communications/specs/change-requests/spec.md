# Spec Delta

## MODIFIED Requirements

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
