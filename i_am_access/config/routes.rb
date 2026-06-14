require "sidekiq/web"

Rails.application.routes.draw do
  # ---------------------------------------------------------------------------
  # Routing decision:
  # URLs are exposed under /api/v1/... while controllers live in the Iam module
  # (app/controllers/iam/*_controller.rb => Iam::UsersController, etc.).
  # We achieve this with `scope module: :iam` nested inside the api/v1 namespaces.
  # So:  /api/v1/users  ->  Iam::UsersController#index
  # ---------------------------------------------------------------------------
  # Path-only scopes for /api/v1 (no module nesting), then `module: :iam` so the
  # controllers resolve to Iam::*Controller (e.g. /api/v1/users ->
  # Iam::UsersController) rather than Api::V1::Iam::*Controller.
  scope "api", as: :api do
    scope "v1", as: :v1 do
      scope module: :iam do
        # ----- Authentication ------------------------------------------------
        # Controller: Iam::AuthController
        post   "auth/login",                 to: "auth#login"
        post   "auth/refresh",               to: "auth#refresh"
        post   "auth/logout",                to: "auth#logout"
        post   "auth/password_reset",        to: "auth#password_reset_request"
        put    "auth/password_reset/:token", to: "auth#password_reset"

        # ----- Current-user profile ------------------------------------------
        # Controller: Iam::ProfileController
        get   "me", to: "profile#show"
        patch "me", to: "profile#update"
        put   "me", to: "profile#update"

        # ----- Users (incl. streamed CSV via format) -------------------------
        # Controller: Iam::UsersController
        # Default to JSON so a plain `/users` request (no Accept header) is not a
        # 406 under respond_to; `/users.csv` still overrides via the extension.
        resources :users, only: %i[index create update destroy], defaults: { format: :json }
        # GET /api/v1/users.csv  ->  Iam::UsersController#index (format: :csv)

        # ----- Roles & permissions (RBAC administration) ---------------------
        # Controller: Iam::RolesController / Iam::PermissionsController
        resources :roles, only: %i[index create update] do
          member do
            post   "permissions",                to: "roles#grant_permission"
            delete "permissions/:permission_id", to: "roles#revoke_permission"
          end
        end
        resources :permissions, only: %i[index]

        # ----- Tenants (platform administration) -----------------------------
        # Controller: Iam::TenantsController
        resources :tenants, only: %i[index show create update]

        # ----- Audit logs (incl. streamed CSV) -------------------------------
        # Controller: Iam::AuditLogsController
        resources :audit_logs, only: %i[index], defaults: { format: :json }
        # GET /api/v1/audit_logs.csv -> Iam::AuditLogsController#index (format: :csv)

        # ----- Notifications -------------------------------------------------
        # Controller: Iam::NotificationsController
        resources :notifications, only: %i[index update]

        # ----- Dashboard -----------------------------------------------------
        # Controller: Iam::DashboardController
        get "dashboard/summary", to: "dashboard#summary"

        # ----- Reports -------------------------------------------------------
        # Controller: Iam::ReportsController
        get "reports/failed_logins", to: "reports#failed_logins"
      end
    end
  end

  # Sidekiq web UI (mount behind auth/network controls in production).
  mount Sidekiq::Web => "/sidekiq"
end
