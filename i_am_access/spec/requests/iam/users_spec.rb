# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Users API", type: :request do
  let(:tenant) { create(:tenant, slug: "users-#{SecureRandom.hex(3)}") }
  let(:admin) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "tenant_admin") }
  end

  def json
    JSON.parse(response.body)
  end

  def auth_header(user)
    token = with_tenant(user.tenant) { Iam::TokenIssuer.issue(user)[:access_token] }
    { "Authorization" => "Bearer #{token}" }
  end

  def invite_payload
    { email: "invitee-#{SecureRandom.hex(3)}@example.com", full_name: "New Hire", role: "teacher" }
  end

  describe "POST /api/v1/users (invite)" do
    it "creates an invited user with the requested role" do
      post "/api/v1/users", params: invite_payload, headers: auth_header(admin)

      expect(response).to have_http_status(:created)
      expect(json["status"]).to eq("invited")
      expect(json["role"]).to eq("teacher")
    end

    it "BUG-3 regression: issues a set-password token and enqueues the activation mailer with it" do
      payload = invite_payload

      expect do
        post "/api/v1/users", params: payload, headers: auth_header(admin)
      end.to have_enqueued_job(Iam::AccountActivationMailerJob)
        .with(hash_including(:user_id, :raw_invite_token))

      user = Iam::User.unscoped.find_by(email: payload[:email])
      expect(user).to be_present
      token_count = Iam::PasswordResetToken.unscoped { Iam::PasswordResetToken.where(user_id: user.id).count }
      expect(token_count).to eq(1)
    end

    it "enqueues an in-app invitation notification" do
      expect do
        post "/api/v1/users", params: invite_payload, headers: auth_header(admin)
      end.to have_enqueued_job(Iam::NotificationDispatchJob)
        .with(hash_including(kind: "account.invited"))
    end

    it "rejects a missing required param with 422" do
      post "/api/v1/users", params: { full_name: "No Email" }, headers: auth_header(admin)
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "PATCH /api/v1/users/:id" do
    it "updates the full_name" do
      target = with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }

      patch "/api/v1/users/#{target.id}", params: { full_name: "Renamed" }, headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(json["full_name"]).to eq("Renamed")
    end

    it "reactivating a locked user clears the failed-login counter" do
      locked = with_tenant(tenant) do
        create(:user, tenant: tenant, status: "locked", failed_login_attempts: 5, role: "teacher")
      end

      patch "/api/v1/users/#{locked.id}", params: { status: "active" }, headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      reloaded = Iam::User.unscoped { Iam::User.find(locked.id) }
      expect(reloaded.status).to eq("active")
      expect(reloaded.failed_login_attempts).to eq(0)
    end

    it "changes the role" do
      target = with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }

      patch "/api/v1/users/#{target.id}", params: { role: "scheduling_coordinator" }, headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(json["role"]).to eq("scheduling_coordinator")
    end
  end

  describe "DELETE /api/v1/users/:id (deactivate)" do
    it "soft-deactivates the user and revokes refresh tokens" do
      target = with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }
      _raw, record = with_tenant(tenant) { Iam::RefreshToken.issue(target) }

      delete "/api/v1/users/#{target.id}", headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(json["status"]).to eq("deactivated")
      expect(record.reload.revoked_at).to be_present
    end
  end

  describe "GET /api/v1/users" do
    it "lists users with pagination meta" do
      with_tenant(tenant) { create_list(:user, 2, tenant: tenant, status: "active", role: "teacher") }

      get "/api/v1/users", headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(json).to include("data", "meta")
      expect(json["meta"]).to include("total_count", "total_pages", "current_page")
    end

    it "filters by status" do
      with_tenant(tenant) { create(:user, tenant: tenant, status: "invited", role: "teacher") }

      get "/api/v1/users", params: { status: "invited" }, headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(json["data"].map { |u| u["status"] }.uniq).to eq(["invited"])
    end
  end
end
