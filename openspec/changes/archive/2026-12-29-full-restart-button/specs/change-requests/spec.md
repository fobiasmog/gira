# Spec Delta

## ADDED Requirements

### Requirement: Reset ends an agent's time on a change
Besides archiving the change and releasing its agent (requirement "Agent of a change"), a reset (spec `change-reset`, "Agent of a reset change") SHALL end an agent's time on a change. The agent SHALL then be picked for the change, and members SHALL be able to pick another agent or clear the pick.

#### Scenario: Another agent after a reset
- **WHEN** Fish is on `export-csv`, and a member resets `export-csv` and then picks Heron for it
- **THEN** Heron is picked for `export-csv`, and Fish is not on it
