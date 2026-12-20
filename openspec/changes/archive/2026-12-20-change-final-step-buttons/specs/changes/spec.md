## MODIFIED Requirements

### Requirement: Merges in the change history
A change's history (requirement "Change history") SHALL also record every merge (spec `change-merges`) asked for, done, failed and cancelled, at its time, with its target branch and strategy, and with the commit of a merge that is done or the reason of one that failed. An entry SHALL name who asked for the merge or, for a cancelled one, who cancelled it.

#### Scenario: Merged
- **WHEN** a member asks to merge the archived change `export-csv` into `main`, and the merge is done with the commit `a1b2c3…`
- **THEN** the history lists the member asking for the merge into `main`, followed by the merge as done with that commit

#### Scenario: Cancelled with its archive request
- **WHEN** a merge of `export-csv` waits for its archive request, as merges asked for together with archiving before the two were separate steps do, and Fish finishes that request as failed
- **THEN** the history lists Fish failing the archive request and the merge as cancelled by Fish
