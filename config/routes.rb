Rails.application.routes.draw do
  root "landing#show"

  resource :session, only: %i[new create destroy]
  resource :registration, only: %i[new create]
  resources :confirmations, param: :token, only: %i[new create show update]
  resources :unlocks, param: :token, only: %i[new create show update]
  resources :passwords, param: :token, only: %i[new create edit update]
  resources :invitations, param: :token, only: :show do
    resource :acceptance, only: :create, module: :invitations
  end

  # OAuth for MCP clients (spec mcp-authorization): authorize and consent,
  # token and revoke. No client administration and no token introspection.
  use_doorkeeper do
    skip_controllers :applications, :authorized_applications, :token_info
    controllers authorizations: "oauth/authorizations", tokens: "oauth/tokens"
  end
  get ".well-known/oauth-authorization-server", to: "oauth/metadata#show", as: :oauth_authorization_server_metadata
  post "oauth/register", to: "oauth/registrations#create", as: :oauth_registration

  # How to connect MCP clients: a redirect to the README.
  get "docs/mcp", to: "mcp_guides#show", as: :mcp_guide

  # For the MCP server only, behind its service key; nginx refuses /internal/.
  namespace :internal do
    resource :mcp_token_exchange, only: :create
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Jobs dashboard, for administrators only (the admin flag is set from the console).
  constraints(AdminConstraint) do
    mount MissionControl::Jobs::Engine, at: "/admin/jobs"
  end

  # Avatars and comment attachments, delivered only to users allowed to see them.
  get "files/:signed_id(/:variant)", to: "files#show", as: :file

  # The single-page application handles every path under /app.
  get "app(/*path)", to: "spa#show", as: :app, format: false

  namespace :api do
    resource :me, only: %i[show update], controller: "me" do
      resource :password, only: :update, module: :me
      resource :avatar, only: :update, module: :me
      resources :api_tokens, only: %i[index create destroy], module: :me
      resources :connections, only: %i[index destroy], module: :me
      # Runners, for their owner (spec agent-runners). Session only.
      resources :runners, only: %i[index create destroy], module: :me do
        resource :secret_rotation, only: :create, module: :runners
      end
    end

    # The runner endpoints, for runners' secrets only (spec agent-runners,
    # "Runner authentication"). Not in the API document.
    scope "runner", module: :runners, as: :runner do
      get "/", to: "profiles#show", as: :profile
      get "agents", to: "agents#index", as: :agents
      post "agents/:agent_id/lease", to: "leases#create", as: :agent_lease
      delete "leases/:id", to: "leases#destroy", as: :lease
      put "changes/:change_id/workspace", to: "workspaces#record", as: :change_workspace
      get "workspaces", to: "workspaces#index", as: :workspaces
      patch "workspaces/:id", to: "workspaces#update", as: :workspace
      delete "workspaces/:id", to: "workspaces#destroy"
      post "requests/:id/output", to: "request_outputs#create", as: :request_output
      post "merges/claim", to: "merges#claim", as: :merge_claim
      post "merges/:id/finish", to: "merges#finish", as: :merge_finish
    end

    resources :teammates, only: :index
    # Agents, for the members of their projects (spec agents). Session only.
    resources :agents, only: %i[index update destroy] do
      scope module: :agents do
        resource :restoration, only: :create
        resources :tokens, only: %i[index create destroy]
      end
    end
    resources :comments, only: %i[update destroy]
    get "announcements", to: "announcements#index"
    delete "announcements", to: "announcements#destroy"
    namespace :statistics do
      resource :overview, only: :show
      resources :deadlines, only: :index
    end

    resources :projects, only: %i[index show create update destroy] do
      scope module: :projects do
        resource :membership, only: :destroy
        resources :invitations, only: %i[index create destroy]
        resources :members, only: %i[index destroy]
        resources :agents, only: %i[index create]
        resources :agent_memberships, only: :create
        resource :board, only: :show
        resources :statuses, only: %i[index create update destroy]
        resources :tasks, only: %i[index show create update destroy] do
          scope module: :tasks do
            resource :placement, only: :update
            resources :subtasks, only: %i[index create]
            resource :completion, only: %i[update destroy]
            resource :label, only: %i[update destroy]
            resource :change, only: :update
            resources :comments, only: %i[index create]
          end
        end
        resources :labels, only: %i[index create]
        resources :openspec_changes, only: :create
        # A change in a path is its id or an open change's name. One file of a
        # change is named by ?path=, which holds slashes.
        resources :changes, only: %i[index show create update] do
          scope module: :changes do
            resource :archival, only: :create
            # Session only, and not in the API document.
            resource :reopening, only: :create
            # Session only, and not in the API document: the order of ideas.
            resource :placement, only: :update
            # Session only, and not in the API document: back to only the idea.
            resource :reset, only: :create
            resources :tasks, only: :index
            resource :file, only: :show
            resources :comments, only: %i[index create]
            # Reading output, and the result of one of its tool calls by the
            # call's id, is session only, and not in the API document.
            resources :requests, only: %i[index create] do
              resource :output, only: :show, module: :requests do
                resources :calls, only: :show, controller: "output_calls"
              end
            end
            resource :agent_release, only: :create
            # Session only, and not in the API document, as is cancelling.
            resources :merges, only: :create
          end
        end
        resources :merges, only: [] do
          post :cancellation, on: :member
          post :resolution, on: :member
        end
        # Requests for the steps of changes, as agents take and finish them.
        resources :requests, only: [] do
          collection do
            post :claim
            post :context_full
          end
          member do
            post :finish
            post :cancellation
            # Session only, and not in the API document.
            post :effort_restart
          end
        end
      end
    end

    # Documentation of the token API, for signed-in users (spec api-documentation).
    get "docs", to: "docs#show"
    get "openapi.yaml", to: "openapi#show", format: false, as: :openapi_document

    # Must stay last in the namespace: unknown API paths get the JSON 404 envelope.
    match "*path", to: "base#route_not_found", via: :all
  end
end
