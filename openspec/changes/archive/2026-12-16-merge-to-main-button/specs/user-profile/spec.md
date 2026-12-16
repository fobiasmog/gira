# Spec Delta

## ADDED Requirements

### Requirement: Squash choice
The system SHALL keep, for each user, whether they squash a change into one commit when they merge it (spec `web-client`, "Squash checkbox"). It SHALL be on until the user chooses otherwise. The user SHALL be able to read and change it with their own profile, and changing it SHALL leave the rest of the profile as it is.

#### Scenario: Never chosen
- **WHEN** a user who has never merged a change reads their profile
- **THEN** the squash choice is on

#### Scenario: Turned off
- **WHEN** a user turns the squash choice off in one browser and then signs in with another
- **THEN** their profile has the squash choice off there too, and their name and language are unchanged
