# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # Free-text bodies written by users (spec security-baseline, "Privacy-preserving logs").
  :body, :description, :message,
  # The lines a worker printed and the results of its tool calls, which can
  # hold anything an agent read (add-tool-results-to-run-log design.md,
  # decision 8). Filters match parts of names, so any *text* is filtered too.
  :text,
  # OAuth authorization codes and PKCE verifiers, also in logged redirect
  # locations; access and refresh tokens are covered by :token (add-mcp-oauth).
  :code
]
