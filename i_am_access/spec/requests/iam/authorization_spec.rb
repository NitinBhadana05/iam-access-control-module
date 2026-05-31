# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Authorization", type: :request do
  let(:tenant) { create(:tenant, slug: "authz-#{SecureRandom.hex(3)}") }
  let(:other_tenant) { create(:tenant, slug: "other-#{SecureRandom.hex(3)}") }

  let(:admin) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "tenant_admin") }
  end
  let(:teacher) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }
  end

  def json
    JSON.parse(response.body)
  end

  def auth_header(user)
    token = with_tenant(user.tenant) { Iam::TokenIssuer.issue(user)[:access_token] }
    { "Authorization" => "Bearer #{token}" }
  end

  def invite_payload
    { email: "new-#{SecureRandom.hex(3)}@example.com", full_name: "New Person", role: "teacher" }
  end

  describe "POST /api/v1/users (invite)" do
    it "TC-AUTHZ-01: a teacher cannot invite users (403 forbidden)" do
      post "/api/v1/users", params: invite_payload, headers: auth_header(teacher)

      expect(response).to have_http_status(:forbidden)
      expect(json["error"]).to eq("forbidden")
    end

    it "TC-AUTHZ-02: a tenant_admin can invite users (201 created)" do
      post "/api/v1/users", params: invite_payload, headers: auth_header(admin)

      expect(response).to have_http_status(:created)
      expect(json["status"]).to eq("invited")
      expect(json["role"]).to eq("teacher")
    end

    it "TC-AUTHZ-03: a permission denial enqueues a permission.denied audit event" do
      expect do
        post "/api/v1/users", params: invite_payload, headers: auth_header(teacher)
      end.to have_enqueued_job(Iam::AuditWriterJob)
        .with(hash_including(event_type: "permission.denied"))
    end
  end

  describe "cross-tenant access" do
    it "TC-AUTHZ-04: a cross-tenant user id returns 404 (no id-guessing oracle)" do
      victim = with_tenant(other_tenant) do
        create(:user, tenant: other_tenant, status: "active", role: "teacher")
      end

      patch "/api/v1/users/#{victim.id}",
            params: { full_name: "Hacked" },
            headers: auth_header(admin)

      expect(response).to have_http_status(:not_found)
      expect(json["error"]).to eq("not_found")
    end
  end

  describe "authentication enforcement" do
    it "TC-AUTHZ-05: a deactivated user is rejected with 401 on the next request" do
      header = auth_header(admin)
      Iam::User.unscoped { Iam::User.find(admin.id).update_columns(status: "deactivated") }

      get "/api/v1/users", headers: header
      expect(response).to have_http_status(:unauthorized)
    end

    it "TC-AUTHZ-06: a request without a bearer token is rejected with 401" do
      get "/api/v1/users"
      expect(response).to have_http_status(:unauthorized)
    end

    it "TC-AUTHZ-07: a locked account cannot log in (423)" do
      locked = with_tenant(tenant) do
        create(:user, tenant: tenant, status: "locked", failed_login_attempts: 5,
                      password: "Password123!", role: "tenant_admin")
      end

      post "/api/v1/auth/login",
           params: { email: locked.email, password: "Password123!", tenant_slug: tenant.slug }

      expect(response).to have_http_status(:locked)
      expect(json["error"]).to eq("account_locked")
    end
  end

  describe "GET /api/v1/users authorization" do
    it "TC-AUTHZ-08: a tenant_admin may list users (200)" do
      get "/api/v1/users", headers: auth_header(admin)
      expect(response).to have_http_status(:ok)
      expect(json).to include("data", "meta")
    end

    it "TC-AUTHZ-09: a teacher may not list users (403)" do
      get "/api/v1/users", headers: auth_header(teacher)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
