# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Auth API", type: :request do
  let(:tenant) { create(:tenant, slug: "acme-#{SecureRandom.hex(3)}") }
  let(:password) { "Password123!" }
  let!(:user) do
    with_tenant(tenant) do
      create(:user, tenant: tenant, email: "login@example.com", password: password,
                    status: "active", role: "tenant_admin")
    end
  end

  def json
    JSON.parse(response.body)
  end

  describe "POST /api/v1/auth/login" do
    it "TC-AUTH-01: logs in with valid credentials and returns a token pair" do
      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }

      expect(response).to have_http_status(:ok)
      expect(json).to include("access_token", "refresh_token", "expires_in", "user")
      expect(json["expires_in"]).to eq(1800)
      expect(json["user"]["email"]).to eq(user.email)
    end

    it "TC-AUTH-02: returns 404 tenant_not_found for an unknown tenant slug" do
      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: "no-such-tenant" }

      expect(response).to have_http_status(:not_found)
      expect(json["error"]).to eq("tenant_not_found")
    end

    it "TC-AUTH-03: returns a generic 401 invalid_credentials for an unknown email" do
      post "/api/v1/auth/login",
           params: { email: "ghost@example.com", password: password, tenant_slug: tenant.slug }

      expect(response).to have_http_status(:unauthorized)
      expect(json["error"]).to eq("invalid_credentials")
    end

    it "TC-AUTH-04: returns a generic 401 invalid_credentials for a wrong password" do
      post "/api/v1/auth/login",
           params: { email: user.email, password: "wrong-password", tenant_slug: tenant.slug }

      expect(response).to have_http_status(:unauthorized)
      expect(json["error"]).to eq("invalid_credentials")
    end

    it "TC-AUTH-05: increments the failed-login counter on a wrong password" do
      post "/api/v1/auth/login",
           params: { email: user.email, password: "wrong", tenant_slug: tenant.slug }

      expect(Iam::User.unscoped { Iam::User.find(user.id) }.failed_login_attempts).to eq(1)
    end

    it "TC-AUTH-06: locks the account (423) after 5 consecutive failures" do
      4.times do
        post "/api/v1/auth/login",
             params: { email: user.email, password: "wrong", tenant_slug: tenant.slug }
        expect(response).to have_http_status(:unauthorized)
      end

      # 5th failure trips the lockout.
      post "/api/v1/auth/login",
           params: { email: user.email, password: "wrong", tenant_slug: tenant.slug }

      reloaded = Iam::User.unscoped { Iam::User.find(user.id) }
      expect(reloaded.status).to eq("locked")
      expect(reloaded.failed_login_attempts).to eq(5)

      # A subsequent attempt (even with the right password) returns 423.
      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }
      expect(response).to have_http_status(:locked)
      expect(json["error"]).to eq("account_locked")
    end

    it "TC-AUTH-07: a locked account cannot log in even with the correct password (423)" do
      Iam::User.unscoped { Iam::User.find(user.id).update_columns(status: "locked", failed_login_attempts: 5) }

      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }

      expect(response).to have_http_status(:locked)
    end

    it "TC-AUTH-08: resets the failed-login counter and stamps last_login_at on success" do
      Iam::User.unscoped { Iam::User.find(user.id).update_columns(failed_login_attempts: 3) }

      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }

      expect(response).to have_http_status(:ok)
      reloaded = Iam::User.unscoped { Iam::User.find(user.id) }
      expect(reloaded.failed_login_attempts).to eq(0)
      expect(reloaded.last_login_at).to be_present
    end

    it "TC-AUTH-09: an invited (non-active) user cannot obtain tokens (401)" do
      Iam::User.unscoped { Iam::User.find(user.id).update_columns(status: "invited") }

      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }

      expect(response).to have_http_status(:unauthorized)
      expect(json["error"]).to eq("invalid_credentials")
    end

    it "TC-AUTH-10: enqueues a login.success audit event" do
      expect do
        post "/api/v1/auth/login",
             params: { email: user.email, password: password, tenant_slug: tenant.slug }
      end.to have_enqueued_job(Iam::AuditWriterJob)
        .with(hash_including(event_type: "login.success"))
    end
  end

  describe "POST /api/v1/auth/refresh" do
    it "TC-AUTH-11: exchanges a valid refresh token for a new pair and rotates the old one" do
      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }
      old_refresh = json["refresh_token"]
      old_access  = json["access_token"]

      post "/api/v1/auth/refresh", params: { refresh_token: old_refresh }

      expect(response).to have_http_status(:ok)
      expect(json["refresh_token"]).to be_present
      expect(json["refresh_token"]).not_to eq(old_refresh)
      expect(json["access_token"]).not_to eq(old_access)

      # The old refresh token is now revoked (single-use).
      post "/api/v1/auth/refresh", params: { refresh_token: old_refresh }
      expect(response).to have_http_status(:unauthorized)
    end

    it "TC-AUTH-12: rejects a revoked/unknown refresh token with 401" do
      post "/api/v1/auth/refresh", params: { refresh_token: "garbage-token" }
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /api/v1/auth/logout" do
    it "TC-AUTH-13: revokes the refresh token and returns 204" do
      post "/api/v1/auth/login",
           params: { email: user.email, password: password, tenant_slug: tenant.slug }
      refresh = json["refresh_token"]

      post "/api/v1/auth/logout", params: { refresh_token: refresh }
      expect(response).to have_http_status(:no_content)

      # The revoked token can no longer be refreshed.
      post "/api/v1/auth/refresh", params: { refresh_token: refresh }
      expect(response).to have_http_status(:unauthorized)
    end

    it "TC-AUTH-13b: logout is idempotent for an unknown token (204)" do
      post "/api/v1/auth/logout", params: { refresh_token: "never-existed" }
      expect(response).to have_http_status(:no_content)
    end
  end

  describe "password reset" do
    it "TC-AUTH-14: password_reset request always returns 204 (no enumeration)" do
      post "/api/v1/auth/password_reset", params: { email: "ghost@example.com", tenant_slug: tenant.slug }
      expect(response).to have_http_status(:no_content)

      post "/api/v1/auth/password_reset", params: { email: user.email, tenant_slug: tenant.slug }
      expect(response).to have_http_status(:no_content)
    end

    it "TC-AUTH-15: a reset token is single-use" do
      raw = SecureRandom.urlsafe_base64(48)
      Iam::PasswordResetToken.unscoped do
        Iam::PasswordResetToken.create!(
          user_id: user.id,
          token_digest: Digest::SHA256.hexdigest(raw),
          expires_at: 1.hour.from_now
        )
      end

      put "/api/v1/auth/password_reset/#{raw}", params: { password: "NewPassword123!" }
      expect(response).to have_http_status(:ok)

      # Reusing the same token now fails.
      put "/api/v1/auth/password_reset/#{raw}", params: { password: "AnotherPass123!" }
      expect(response).to have_http_status(:bad_request)
    end

    it "TC-AUTH-15b: an expired reset token is rejected with 400" do
      raw = SecureRandom.urlsafe_base64(48)
      Iam::PasswordResetToken.unscoped do
        Iam::PasswordResetToken.create!(
          user_id: user.id,
          token_digest: Digest::SHA256.hexdigest(raw),
          expires_at: 1.hour.ago
        )
      end

      put "/api/v1/auth/password_reset/#{raw}", params: { password: "NewPassword123!" }
      expect(response).to have_http_status(:bad_request)
    end
  end
end
