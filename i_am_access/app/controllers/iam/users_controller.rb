# frozen_string_literal: true

require "securerandom"
require "csv"

module Iam
  # User management within a tenant: listing, inviting, updating and
  # deactivating. All lookups go through the tenant default-scope, so a
  # cross-tenant id simply yields RecordNotFound (404) -> no id-guessing oracle.
  #
  # The streamed CSV export of /api/v1/users.csv is served by the index action
  # responding to the :csv format.
  class UsersController < BaseController
    include ActionController::Live

    # GET /api/v1/users(.csv)
    def index
      authorize!("user", "read")

      scope = filtered_users

      respond_to do |format|
        format.json do
          records, meta = paginate(scope.order(created_at: :desc).preload(:roles))
          render json: { data: Iam::UserSerializer.collection(records), meta: meta }, status: :ok
        end
        format.csv { stream_users_csv(scope.order(:full_name).preload(:roles)) }
      end
    end

    # POST /api/v1/users  -> invite a new user (status: invited)
    def create
      authorize!("user", "create")

      role = find_role!(invite_params[:role])

      user = nil
      raw_invite_token = nil
      Iam::User.with_tenant(Current.tenant) do
        user = Iam::User.new(
          email: invite_params[:email],
          full_name: invite_params[:full_name],
          status: "invited",
          tenant_id: Current.tenant.id
        )
        # A random password no one knows; the invitee sets their own via the
        # set-password token below.
        user.password = SecureRandom.base58(24)
        user.save!
        assign_role!(user, role)

        # Reuse the password-reset token as the initial set-password token. Only
        # the raw value is emailed; the row stores its SHA256 digest.
        raw_invite_token, = Iam::PasswordResetToken.issue(user)
      end

      Iam::AccountActivationMailerJob.perform_later(user_id: user.id, raw_invite_token: raw_invite_token)
      Iam::NotificationDispatchJob.perform_later(
        tenant_id: Current.tenant.id,
        user_id: user.id,
        kind: "account.invited",
        title: "You've been invited",
        body: "An account has been created for you. Check your email to activate it."
      )

      audit!("user.invited", target_user_id: user.id, email: user.email, role: role.name)

      render json: Iam::UserSerializer.call(user.tap { |u| u.roles.reload }), status: :created
    end

    # PATCH /api/v1/users/:id
    def update
      authorize!("user", "update")

      user = scoped_users.find(params[:id])

      changes = {}
      changes[:full_name] = update_params[:full_name] if update_params.key?(:full_name)
      changes[:status]    = update_params[:status]    if update_params.key?(:status)
      # Reactivating (e.g. from locked/deactivated) clears the lockout counter so
      # the user can authenticate again.
      changes[:failed_login_attempts] = 0 if changes[:status] == Iam::User::ACTIVE

      role_changed = false
      Iam::User.with_tenant(Current.tenant) do
        user.update!(changes) if changes.any?

        if update_params.key?(:role) && update_params[:role].present?
          new_role = find_role!(update_params[:role])
          role_changed = replace_role!(user, new_role)
        end
      end

      audit!("role.updated", target_user_id: user.id, role: update_params[:role]) if role_changed
      if changes.key?(:status)
        audit!("user.status_changed", target_user_id: user.id, status: changes[:status])
      end

      render json: Iam::UserSerializer.call(user.tap { |u| u.roles.reload }), status: :ok
    end

    # DELETE /api/v1/users/:id  -> deactivate (soft) + revoke refresh tokens
    def destroy
      authorize!("user", "delete")

      user = scoped_users.find(params[:id])

      Iam::User.with_tenant(Current.tenant) do
        if user.respond_to?(:deactivate!)
          user.deactivate!
        else
          user.update!(status: "deactivated")
        end
      end

      revoke_refresh_tokens(user)

      audit!("user.deactivated", target_user_id: user.id, email: user.email)

      render json: Iam::UserSerializer.call(user.tap { |u| u.roles.reload }), status: :ok
    end

    private

    # ----- scoping / filtering -----------------------------------------------

    # Tenant-scoped base relation (default_scope enforces Current.tenant).
    def scoped_users
      Iam::User.where(tenant_id: Current.tenant.id)
    end

    def filtered_users
      scope = scoped_users
      scope = scope.where(status: params[:status]) if params[:status].present?

      if params[:role].present?
        scope = scope.joins(:roles).where(iam_roles_alias => { name: params[:role] }).distinct
      end

      scope
    end

    # Determine the join table/association table name for the role filter.
    def iam_roles_alias
      Iam::Role.table_name.to_sym
    end

    # ----- role assignment ---------------------------------------------------

    def find_role!(name)
      Iam::Role.find_by!(name: name)
    end

    def assign_role!(user, role)
      Iam::UserRole.create!(user_id: user.id, role_id: role.id)
    end

    # Replace the user's role set with a single role. Returns true if changed.
    def replace_role!(user, role)
      existing = Iam::UserRole.where(user_id: user.id).pluck(:role_id)
      return false if existing == [role.id]

      Iam::UserRole.where(user_id: user.id).delete_all
      Iam::UserRole.create!(user_id: user.id, role_id: role.id)
      true
    end

    def revoke_refresh_tokens(user)
      Iam::RefreshToken.unscoped do
        Iam::RefreshToken
          .where(user_id: user.id, revoked_at: nil)
          .update_all(revoked_at: Time.current)
      end
    end

    # ----- params ------------------------------------------------------------

    def invite_params
      params.permit(:email, :full_name, :role).tap do |p|
        p.require(:email)
        p.require(:role)
      end
    end

    def update_params
      params.permit(:full_name, :role, :status)
    end

    # ----- CSV streaming -----------------------------------------------------

    def stream_users_csv(scope)
      response.headers["Content-Type"] = "text/csv; charset=utf-8"
      response.headers["Content-Disposition"] = %(attachment; filename="users.csv")
      response.headers["Last-Modified"] = Time.current.httpdate

      writer = response.stream
      writer.write(CSV.generate_line(%w[name email role status last_login]))

      scope.find_each do |user|
        writer.write(CSV.generate_line([
          user.full_name,
          user.email,
          user.roles.first&.name,
          user.status,
          user.last_login_at&.iso8601
        ]))
      end
    ensure
      response.stream.close
    end
  end
end
