# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2027_01_01_170000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "agent_leases", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.bigint "runner_id", null: false
    t.datetime "renewed_at", null: false
    t.datetime "ended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "cloned_project_ids", array: true
    t.index ["agent_id"], name: "index_agent_leases_live", unique: true, where: "(ended_at IS NULL)"
    t.index ["agent_id"], name: "index_agent_leases_on_agent_id"
    t.index ["runner_id"], name: "index_agent_leases_on_runner_id"
  end

  create_table "agents", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "created_by_id", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "model"
    t.text "instructions"
    t.datetime "stopped_at"
    t.index ["created_by_id"], name: "index_agents_on_created_by_id"
    t.index ["user_id"], name: "index_agents_on_user_id", unique: true
  end

  create_table "announcement_dismissals", force: :cascade do |t|
    t.bigint "announcement_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["announcement_id", "user_id"], name: "index_announcement_dismissals_on_announcement_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_announcement_dismissals_on_user_id"
  end

  create_table "announcements", force: :cascade do |t|
    t.text "body", null: false
    t.boolean "welcome", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "api_tokens", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "access", null: false
    t.string "token_digest", null: false
    t.string "last_characters", null: false
    t.datetime "expires_at", null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "oauth_access_token_id"
    t.bigint "issuer_id"
    t.string "channels"
    t.bigint "agent_lease_id"
    t.index ["agent_lease_id"], name: "index_api_tokens_on_agent_lease_id", unique: true
    t.index ["expires_at"], name: "index_api_tokens_on_expires_at"
    t.index ["issuer_id"], name: "index_api_tokens_on_issuer_id"
    t.index ["oauth_access_token_id"], name: "index_api_tokens_on_oauth_access_token_id"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
    t.check_constraint "oauth_access_token_id IS NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL OR oauth_access_token_id IS NOT NULL AND issuer_id IS NULL AND channels IS NULL AND agent_lease_id IS NULL OR oauth_access_token_id IS NULL AND issuer_id IS NOT NULL AND channels IS NOT NULL AND (channels::text = ANY (ARRAY['api'::character varying, 'mcp'::character varying, 'api_mcp'::character varying]::text[]))", name: "api_tokens_kind"
  end

  create_table "change_events", force: :cascade do |t|
    t.bigint "change_id", null: false
    t.bigint "actor_id", null: false
    t.string "kind", null: false
    t.string "phase"
    t.string "paths", array: true
    t.datetime "created_at", null: false
    t.bigint "agent_id"
    t.index ["actor_id"], name: "index_change_events_on_actor_id"
    t.index ["change_id"], name: "index_change_events_on_change_id"
    t.check_constraint "kind::text = 'phase'::text AND (phase::text = ANY (ARRAY['idea'::character varying, 'exploring'::character varying, 'proposed'::character varying, 'implementing'::character varying]::text[])) AND paths IS NULL AND agent_id IS NULL OR kind::text = 'import'::text AND phase IS NULL AND paths IS NOT NULL AND agent_id IS NULL OR kind::text = 'release'::text AND phase IS NULL AND paths IS NULL AND agent_id IS NOT NULL OR (kind::text = ANY (ARRAY['block'::character varying, 'restart'::character varying, 'reopen'::character varying]::text[])) AND phase IS NULL AND paths IS NULL AND agent_id IS NULL", name: "change_events_kind"
  end

  create_table "change_files", force: :cascade do |t|
    t.bigint "change_id", null: false
    t.string "path", null: false
    t.text "text", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["change_id", "path"], name: "index_change_files_on_change_id_and_path", unique: true
  end

  create_table "change_merges", force: :cascade do |t|
    t.bigint "change_id", null: false
    t.bigint "change_request_id"
    t.string "strategy", null: false
    t.string "target_branch", null: false
    t.string "state", default: "waiting", null: false
    t.bigint "requested_by_id", null: false
    t.bigint "cancelled_by_id"
    t.datetime "taken_at"
    t.datetime "finished_at"
    t.string "commit_sha"
    t.string "failure_reason"
    t.text "failure_files", default: [], null: false, array: true
    t.text "failure_detail"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cancelled_by_id"], name: "index_change_merges_on_cancelled_by_id"
    t.index ["change_id"], name: "index_change_merges_on_change_id"
    t.index ["change_id"], name: "index_change_merges_open", unique: true, where: "((state)::text = ANY ((ARRAY['waiting'::character varying, 'running'::character varying])::text[]))"
    t.index ["change_request_id"], name: "index_change_merges_on_change_request_id"
    t.index ["requested_by_id"], name: "index_change_merges_on_requested_by_id"
    t.check_constraint "(failure_reason IS NOT NULL) = (state::text = 'failed'::text) AND (commit_sha IS NULL OR state::text = 'done'::text)", name: "change_merges_outcome"
    t.check_constraint "failure_reason::text = ANY (ARRAY['conflict'::character varying, 'target_missing'::character varying, 'branch_missing'::character varying, 'uncommitted'::character varying, 'target_in_use'::character varying, 'error'::character varying]::text[])", name: "change_merges_failure_reason"
    t.check_constraint "state::text = ANY (ARRAY['waiting'::character varying, 'running'::character varying, 'done'::character varying, 'failed'::character varying, 'cancelled'::character varying]::text[])", name: "change_merges_state"
    t.check_constraint "strategy::text = ANY (ARRAY['squash'::character varying, 'merge'::character varying, 'rebase'::character varying]::text[])", name: "change_merges_strategy"
  end

  create_table "change_requests", force: :cascade do |t|
    t.bigint "change_id", null: false
    t.string "kind", null: false
    t.string "state", default: "waiting", null: false
    t.bigint "requested_by_id", null: false
    t.bigint "taken_by_id"
    t.bigint "finished_by_id"
    t.datetime "taken_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "output_lines_count", default: 0, null: false
    t.boolean "output_cut", default: false, null: false
    t.datetime "output_at"
    t.boolean "restart", default: false, null: false
    t.bigint "results_size", default: 0, null: false
    t.boolean "results_cut", default: false, null: false
    t.string "effort"
    t.index ["change_id"], name: "index_change_requests_on_change_id"
    t.index ["change_id"], name: "index_change_requests_open", unique: true, where: "((state)::text = ANY (ARRAY[('waiting'::character varying)::text, ('taken'::character varying)::text]))"
    t.index ["created_at", "id"], name: "index_change_requests_waiting", where: "((state)::text = 'waiting'::text)"
    t.index ["finished_by_id"], name: "index_change_requests_on_finished_by_id"
    t.index ["requested_by_id"], name: "index_change_requests_on_requested_by_id"
    t.index ["taken_by_id"], name: "index_change_requests_on_taken_by_id"
    t.check_constraint "effort::text = ANY (ARRAY['low'::character varying, 'medium'::character varying, 'high'::character varying, 'xhigh'::character varying, 'max'::character varying]::text[])", name: "change_requests_effort"
    t.check_constraint "kind::text = ANY (ARRAY['explore'::character varying::text, 'propose'::character varying::text, 'implement'::character varying::text, 'archive'::character varying::text, 'reply'::character varying::text])", name: "change_requests_kind"
    t.check_constraint "state::text = ANY (ARRAY['waiting'::character varying::text, 'taken'::character varying::text, 'done'::character varying::text, 'failed'::character varying::text, 'cancelled'::character varying::text])", name: "change_requests_state"
  end

  create_table "changes", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "name", null: false
    t.datetime "archived_at"
    t.text "tasks_text"
    t.bigint "imported_by_id"
    t.datetime "imported_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "idea"
    t.string "phase", default: "idea", null: false
    t.bigint "agent_id"
    t.datetime "agent_taken_at"
    t.datetime "agent_blocked_at"
    t.string "base_branch", default: "main", null: false
    t.uuid "agent_session_id"
    t.integer "position"
    t.string "effort"
    t.index ["agent_id"], name: "index_changes_on_agent_id"
    t.index ["imported_by_id"], name: "index_changes_on_imported_by_id"
    t.index ["project_id", "name"], name: "index_changes_on_project_id_and_name_open", unique: true, where: "(archived_at IS NULL)"
    t.index ["project_id", "position"], name: "index_changes_on_project_id_and_position"
    t.index ["project_id"], name: "index_changes_on_project_id"
    t.check_constraint "(agent_taken_at IS NULL OR agent_id IS NOT NULL) AND (agent_blocked_at IS NULL OR agent_taken_at IS NOT NULL)", name: "changes_agent"
    t.check_constraint "\"position\" IS NULL OR phase::text = 'idea'::text AND archived_at IS NULL", name: "changes_position"
    t.check_constraint "agent_session_id IS NULL OR agent_taken_at IS NOT NULL", name: "changes_agent_session"
    t.check_constraint "effort::text = ANY (ARRAY['low'::character varying, 'medium'::character varying, 'high'::character varying, 'xhigh'::character varying, 'max'::character varying]::text[])", name: "changes_effort"
    t.check_constraint "phase::text = ANY (ARRAY['idea'::character varying::text, 'exploring'::character varying::text, 'proposed'::character varying::text, 'implementing'::character varying::text])", name: "changes_phase"
  end

  create_table "comments", force: :cascade do |t|
    t.bigint "task_id"
    t.bigint "author_id", null: false
    t.text "body", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "change_id"
    t.index ["author_id"], name: "index_comments_on_author_id"
    t.index ["change_id"], name: "index_comments_on_change_id"
    t.index ["task_id"], name: "index_comments_on_task_id"
    t.check_constraint "num_nonnulls(task_id, change_id) = 1", name: "comments_task_or_change"
  end

  create_table "context_readings", force: :cascade do |t|
    t.bigint "change_request_id", null: false
    t.bigint "change_id", null: false
    t.uuid "stream", null: false
    t.integer "seq", null: false
    t.datetime "read_at", null: false
    t.string "provider", limit: 50, null: false
    t.string "model", limit: 200, null: false
    t.string "effort", limit: 50
    t.integer "tokens", null: false
    t.integer "window_tokens"
    t.datetime "created_at", null: false
    t.index ["change_id", "read_at", "id"], name: "index_context_readings_by_change"
    t.index ["change_request_id", "read_at", "id"], name: "index_context_readings_latest"
    t.index ["change_request_id", "stream", "seq"], name: "index_context_readings_unique", unique: true
    t.check_constraint "seq > 0", name: "context_readings_seq"
    t.check_constraint "tokens >= 0", name: "context_readings_tokens"
    t.check_constraint "window_tokens IS NULL OR window_tokens > 0", name: "context_readings_window"
  end

  create_table "invitations", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "inviter_id", null: false
    t.string "email", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "accepted_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "project_id, lower((email)::text)", name: "index_invitations_one_pending_per_email", unique: true, where: "((accepted_at IS NULL) AND (revoked_at IS NULL))"
    t.index ["inviter_id"], name: "index_invitations_on_inviter_id"
    t.index ["token_digest"], name: "index_invitations_on_token_digest", unique: true
  end

  create_table "labels", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "title", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "project_id, lower((title)::text)", name: "index_labels_unique_title_per_project", unique: true
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "checked_in_at"
    t.index ["project_id", "user_id"], name: "index_memberships_on_project_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "oauth_access_grants", force: :cascade do |t|
    t.bigint "resource_owner_id", null: false
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.string "code_challenge"
    t.string "code_challenge_method"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", force: :cascade do |t|
    t.bigint "resource_owner_id", null: false
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.string "refresh_token"
    t.integer "expires_in"
    t.string "scopes"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.string "previous_refresh_token", default: "", null: false
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", force: :cascade do |t|
    t.string "name", null: false
    t.string "uid", null: false
    t.string "secret"
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.boolean "confidential", default: false, null: false
    t.string "registration", null: false
    t.datetime "metadata_fetched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "first_authorized_at"
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
    t.check_constraint "registration::text = ANY (ARRAY['cimd'::character varying::text, 'dcr'::character varying::text])", name: "oauth_applications_registration"
  end

  create_table "projects", force: :cascade do |t|
    t.string "title", null: false
    t.string "short_name", null: false
    t.bigint "owner_id", null: false
    t.integer "last_task_number", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_id"], name: "index_projects_on_owner_id"
  end

  create_table "request_output_lines", force: :cascade do |t|
    t.bigint "change_request_id", null: false
    t.uuid "stream", null: false
    t.integer "seq", null: false
    t.text "text", null: false
    t.datetime "created_at", null: false
    t.string "call_id", limit: 100
    t.index ["change_request_id", "id"], name: "index_request_output_lines_reading"
    t.index ["change_request_id", "stream", "seq"], name: "index_request_output_lines_unique", unique: true
    t.check_constraint "char_length(text) <= 4000", name: "request_output_lines_text"
    t.check_constraint "seq > 0", name: "request_output_lines_seq"
  end

  create_table "request_tool_results", force: :cascade do |t|
    t.bigint "change_request_id", null: false
    t.string "call_id", limit: 100, null: false
    t.bigint "offset", null: false
    t.integer "length", null: false
    t.integer "size", null: false
    t.boolean "error", default: false, null: false
    t.boolean "cut", default: false, null: false
    t.datetime "created_at", null: false
    t.index ["change_request_id", "call_id"], name: "index_request_tool_results_unique", unique: true
    t.check_constraint "\"offset\" >= 0 AND length > 0 AND size >= 0", name: "request_tool_results_bytes"
  end

  create_table "runners", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "last_characters", null: false
    t.datetime "last_contact_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_runners_on_token_digest", unique: true
    t.index ["user_id"], name: "index_runners_on_user_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.binary "key", null: false
    t.binary "value", null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "statuses", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "title", null: false
    t.string "color"
    t.integer "position", null: false
    t.boolean "done", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_statuses_on_project_id"
    t.index ["project_id"], name: "index_statuses_one_done_per_project", unique: true, where: "done"
  end

  create_table "tasks", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.integer "number", null: false
    t.string "title", null: false
    t.text "description", default: "", null: false
    t.bigint "creator_id", null: false
    t.bigint "assignee_id"
    t.bigint "status_id", null: false
    t.integer "position"
    t.bigint "parent_id"
    t.bigint "label_id"
    t.datetime "deadline"
    t.boolean "important", default: false, null: false
    t.datetime "completed_at"
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "change_id"
    t.boolean "in_tasks_md", default: false, null: false
    t.index ["assignee_id"], name: "index_tasks_on_assignee_id"
    t.index ["change_id"], name: "index_tasks_on_change_id"
    t.index ["creator_id"], name: "index_tasks_on_creator_id"
    t.index ["label_id"], name: "index_tasks_on_label_id"
    t.index ["parent_id"], name: "index_tasks_on_parent_id"
    t.index ["project_id", "number"], name: "index_tasks_on_project_id_and_number", unique: true
    t.index ["status_id"], name: "index_tasks_on_status_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "confirmed_at"
    t.integer "failed_login_attempts", default: 0, null: false
    t.datetime "locked_until"
    t.string "name", null: false
    t.string "lang", default: "en", null: false
    t.jsonb "contact_links", default: {}, null: false
    t.boolean "admin", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "squash_merges", default: true, null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  create_table "workspaces", force: :cascade do |t|
    t.bigint "change_id", null: false
    t.bigint "runner_id", null: false
    t.text "path", null: false
    t.string "branch", null: false
    t.string "base_branch", null: false
    t.string "state", default: "active", null: false
    t.string "head_commit"
    t.boolean "uncommitted"
    t.datetime "checkpoint_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["change_id"], name: "index_workspaces_on_change_id", unique: true
    t.index ["runner_id"], name: "index_workspaces_on_runner_id"
    t.check_constraint "(head_commit IS NULL) = (checkpoint_at IS NULL) AND (uncommitted IS NULL) = (checkpoint_at IS NULL)", name: "workspaces_checkpoint"
    t.check_constraint "state::text = ANY (ARRAY['active'::character varying, 'kept'::character varying, 'removed'::character varying, 'discarding'::character varying]::text[])", name: "workspaces_state"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "agent_leases", "runners"
  add_foreign_key "agent_leases", "users", column: "agent_id"
  add_foreign_key "agents", "users"
  add_foreign_key "agents", "users", column: "created_by_id"
  add_foreign_key "announcement_dismissals", "announcements"
  add_foreign_key "announcement_dismissals", "users"
  add_foreign_key "api_tokens", "agent_leases"
  add_foreign_key "api_tokens", "oauth_access_tokens", on_delete: :cascade
  add_foreign_key "api_tokens", "users"
  add_foreign_key "api_tokens", "users", column: "issuer_id"
  add_foreign_key "change_events", "changes"
  add_foreign_key "change_events", "users", column: "actor_id"
  add_foreign_key "change_events", "users", column: "agent_id"
  add_foreign_key "change_files", "changes"
  add_foreign_key "change_merges", "change_requests"
  add_foreign_key "change_merges", "changes"
  add_foreign_key "change_merges", "users", column: "cancelled_by_id"
  add_foreign_key "change_merges", "users", column: "requested_by_id"
  add_foreign_key "change_requests", "changes"
  add_foreign_key "change_requests", "users", column: "finished_by_id"
  add_foreign_key "change_requests", "users", column: "requested_by_id"
  add_foreign_key "change_requests", "users", column: "taken_by_id"
  add_foreign_key "changes", "projects"
  add_foreign_key "changes", "users", column: "agent_id"
  add_foreign_key "changes", "users", column: "imported_by_id"
  add_foreign_key "comments", "changes"
  add_foreign_key "comments", "tasks"
  add_foreign_key "comments", "users", column: "author_id"
  add_foreign_key "context_readings", "change_requests", on_delete: :cascade
  add_foreign_key "context_readings", "changes", on_delete: :cascade
  add_foreign_key "invitations", "projects"
  add_foreign_key "invitations", "users", column: "inviter_id"
  add_foreign_key "labels", "projects"
  add_foreign_key "memberships", "projects"
  add_foreign_key "memberships", "users"
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id", on_delete: :cascade
  add_foreign_key "oauth_access_grants", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "projects", "users", column: "owner_id"
  add_foreign_key "request_output_lines", "change_requests", on_delete: :cascade
  add_foreign_key "request_tool_results", "change_requests", on_delete: :cascade
  add_foreign_key "runners", "users"
  add_foreign_key "sessions", "users"
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "statuses", "projects"
  add_foreign_key "tasks", "changes"
  add_foreign_key "tasks", "labels", on_delete: :nullify
  add_foreign_key "tasks", "projects"
  add_foreign_key "tasks", "statuses"
  add_foreign_key "tasks", "tasks", column: "parent_id"
  add_foreign_key "tasks", "users", column: "assignee_id"
  add_foreign_key "tasks", "users", column: "creator_id"
  add_foreign_key "workspaces", "changes"
  add_foreign_key "workspaces", "runners"
end
