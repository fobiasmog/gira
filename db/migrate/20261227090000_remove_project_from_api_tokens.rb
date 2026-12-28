# Personal tokens reach every project of their owner (spec api-tokens,
# "Token reach"; easy-project-adding design.md, decision 1).
#
# - Drops api_tokens.project_id, with its index and foreign key. Existing
#   personal tokens are widened: Current#projects gives them their owner's
#   non-archived projects, as it does connection tokens.
# - A personal token is now the row whose oauth_access_token_id, issuer_id,
#   channels and agent_lease_id are all null; the other two kinds are as
#   they were.
class RemoveProjectFromApiTokens < ActiveRecord::Migration[8.1]
  OLD_KINDS = <<~SQL.squish
    (project_id IS NOT NULL AND oauth_access_token_id IS NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL)
    OR (project_id IS NULL AND oauth_access_token_id IS NOT NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL)
    OR (project_id IS NULL AND oauth_access_token_id IS NULL AND issuer_id IS NOT NULL
      AND channels IS NOT NULL AND channels IN ('api', 'mcp', 'api_mcp'))
  SQL
  KINDS = <<~SQL.squish
    (oauth_access_token_id IS NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL)
    OR (oauth_access_token_id IS NOT NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL)
    OR (oauth_access_token_id IS NULL AND issuer_id IS NOT NULL
      AND channels IS NOT NULL AND channels IN ('api', 'mcp', 'api_mcp'))
  SQL

  def up
    remove_check_constraint :api_tokens, name: "api_tokens_kind"
    remove_reference :api_tokens, :project, foreign_key: true, index: true
    add_check_constraint :api_tokens, KINDS, name: "api_tokens_kind"
  end

  # A personal token's project is gone, and cannot be given back, so
  # personal tokens are deleted: their users create new ones once this is
  # migrated again.
  def down
    execute <<~SQL.squish
      DELETE FROM api_tokens
      WHERE oauth_access_token_id IS NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL
    SQL
    remove_check_constraint :api_tokens, name: "api_tokens_kind"
    add_reference :api_tokens, :project, foreign_key: true, index: true
    add_check_constraint :api_tokens, OLD_KINDS, name: "api_tokens_kind"
  end
end
