# Spec Delta

## REMOVED Requirements

### Requirement: Send feedback
**Reason**: The form is not needed, and without it there is one thing less to run and configure.
**Migration**: None in the app. `POST /api/feedback` answers as any unknown API path does, with HTTP 404. Operators can delete the credential `feedback.operators_email`.

### Requirement: Feedback rate limit
**Reason**: Removed with "Send feedback", which it limited.
**Migration**: None.
