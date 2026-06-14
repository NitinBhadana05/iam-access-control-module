# frozen_string_literal: true

require "digest"

module Iam
  # Authentication endpoints: login, token refresh, logout and the two-step
  # password reset flow.
  #
  # None of these run inside an authenticated session, so the global
  # authentication / tenant before_actions are skipped. Tenant context is
  # established explicitly per-action from the supplied tenant_slug (or, for
  # refresh/logout, derived from the token's owning user).
  class AuthController < BaseController
    LOCKOUT_THRESHOLD = 5
    LOCKOUT_RETRY_AFTER = 1800 # seconds

    skip_before_action :authenticate_request,
                       only: %i[login refresh logout password_reset_request password_reset]
    skip_before_action :set_current_tenant,
                       only: %i[login refresh logout password_reset_request password_reset]

    # POST /api/v1/auth/login
    # body: { email, password, tenant_slug }
    def login
      tenant = Iam::Tenant.find_by(slug: params[:tenant_slug], status: "active")
      return render_error("tenant_not_found", :not_found) if tenant.nil?

      user = Iam::User.with_tenant(tenant) { Iam::User.find_by(email: params[:email]) }

      # Account already locked -> 423 (don't leak whether the password is right).
      if user&.status == "locked"
        Current.tenant = tenant
        Current.user = user
        audit!("login.failure", reason: "locked", email: params[:email].to_s)
        return render_error("account_locked", :locked, { retry_after: LOCKOUT_RETRY_AFTER })
      end

      unless user && user.authenticate(params[:password].to_s)
        register_failed_login!(user, tenant)
        return render_error("invalid_credentials", :unauthorized)
      end

      # Only 'active' users may obtain tokens (invited/deactivated cannot log in).
      unless user.active?
        Current.tenant = tenant
        Current.user = user
        audit!("login.failure", reason: "inactive", email: params[:email].to_s)
        return render_error("invalid_credentials", :unauthorized)
      end

      Current.tenant = tenant
      Current.user = user

      reset_failed_logins!(user)

      tokens = Iam::TokenIssuer.issue(user)
      audit!("login.success", email: user.email)

      render json: token_payload(tokens, user), status: :ok
    end

    # POST /api/v1/auth/refresh
    # body: { refresh_token }
    def refresh
      raw = params[:refresh_token].to_s
      record = active_refresh_token(raw)
      raise Iam::Errors::InvalidToken, "invalid refresh token" if record.nil?

      user = Iam::User.unscoped { Iam::User.find_by(id: record.user_id) }
      raise Iam::Errors::InvalidToken, "invalid refresh token" unless user&.active?

      tenant = Iam::Tenant.find_by(id: user.tenant_id, status: "active")
      raise Iam::Errors::InvalidToken, "tenant unavailable" if tenant.nil?

      Current.tenant = tenant
      Current.user = user

      # Single-use rotation: revoke the presented token, then issue a fresh pair.
      record.update!(revoked_at: Time.current)
      tokens = Iam::TokenIssuer.issue(user)

      render json: token_payload(tokens, user), status: :ok
    end

    # POST /api/v1/auth/logout
    # body: { refresh_token }  -> 204 (idempotent)
    def logout
      raw = params[:refresh_token].to_s
      record = Iam::RefreshToken.unscoped { Iam::RefreshToken.find_by(token_digest: digest(raw)) } if raw.present?
      record&.update!(revoked_at: Time.current) if record && record.revoked_at.nil?

      head :no_content
    end

    # POST /api/v1/auth/password_reset
    # body: { email, tenant_slug }  -> ALWAYS 204 (no user enumeration)
    def password_reset_request
      tenant = Iam::Tenant.find_by(slug: params[:tenant_slug], status: "active")

      if tenant
        user = Iam::User.with_tenant(tenant) { Iam::User.find_by(email: params[:email]) }
        if user
          # Only the raw token is emailed; the row stores its SHA256 digest.
          raw_reset_token, = Iam::PasswordResetToken.issue(user)
          Iam::PasswordResetMailerJob.perform_later(user_id: user.id, raw_reset_token: raw_reset_token)
        end
      end

      head :no_content
    end

    # PUT /api/v1/auth/password_reset/:token
    # body: { password }  -> 200 on success, 400 otherwise
    def password_reset
      raw = params[:token].to_s
      record = active_password_reset_token(raw)
      return render_error("invalid_or_expired_token", :bad_request) if record.nil?

      user = Iam::User.unscoped { Iam::User.find_by(id: record.user_id) }
      return render_error("invalid_or_expired_token", :bad_request) if user.nil?

      tenant = Iam::Tenant.find_by(id: user.tenant_id)
      Current.tenant = tenant
      Current.user = user

      user.password = params[:password].to_s
      user.failed_login_attempts = 0
      # Successfully consuming the emailed token proves the user controls that
      # mailbox, so an invited (email-unverified) OR locked account is activated
      # and can authenticate immediately. This closes the signup -> verify-email
      # -> activate loop for invited users.
      was_invited = user.status == "invited"
      user.status = "active" if %w[invited locked].include?(user.status)

      if user.save
        record.update!(used_at: Time.current)
        # Invalidate any outstanding refresh tokens after a credential change.
        revoke_all_refresh_tokens(user)
        if was_invited
          audit!("account.activated", email: user.email)
        else
          audit!("password.reset", email: user.email)
        end
        render json: { status: was_invited ? "account_activated" : "password_reset" }, status: :ok
      else
        render_error("validation_failed", :bad_request, validation_details(user))
      end
    end

    private

    # ----- failed-login / lockout bookkeeping --------------------------------

    def register_failed_login!(user, tenant)
      Current.tenant = tenant
      if user
        Current.user = user
        # Atomic increment to avoid lost updates under concurrent attempts.
        user.increment!(:failed_login_attempts)

        if user.failed_login_attempts >= LOCKOUT_THRESHOLD && user.status != "locked"
          user.update_columns(status: "locked", updated_at: Time.current)
          audit!("account.locked", email: user.email, attempts: user.failed_login_attempts)
        end

        audit!("login.failure", reason: "bad_password", email: user.email)
      else
        # Unknown user: still record a failure for monitoring, no PII beyond input.
        audit!("login.failure", reason: "unknown_user", email: params[:email].to_s)
      end
    end

    def reset_failed_logins!(user)
      user.update!(failed_login_attempts: 0, last_login_at: Time.current)
    end

    # ----- token lookups -----------------------------------------------------

    def active_refresh_token(raw)
      return nil if raw.blank?

      Iam::RefreshToken.unscoped do
        Iam::RefreshToken
          .where(token_digest: digest(raw), revoked_at: nil)
          .where("expires_at > ?", Time.current)
          .first
      end
    end

    def active_password_reset_token(raw)
      return nil if raw.blank?

      Iam::PasswordResetToken.unscoped do
        Iam::PasswordResetToken
          .where(token_digest: digest(raw), used_at: nil)
          .where("expires_at > ?", Time.current)
          .first
      end
    end

    def revoke_all_refresh_tokens(user)
      Iam::RefreshToken.unscoped do
        Iam::RefreshToken
          .where(user_id: user.id, revoked_at: nil)
          .update_all(revoked_at: Time.current)
      end
    end

    def digest(raw)
      Digest::SHA256.hexdigest(raw)
    end

    # ----- response shaping --------------------------------------------------

    def token_payload(tokens, user)
      {
        access_token: tokens[:access_token],
        refresh_token: tokens[:refresh_token],
        expires_in: tokens[:expires_in],
        user: Iam::UserSerializer.call(user)
      }
    end
  end
end
