# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Audit Logs API", type: :request do
  let(:tenant) { create(:tenant, slug: "audit-#{SecureRandom.hex(3)}") }
  let(:admin) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "tenant_admin") }
  end
  let(:teacher) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }
  end

  def json
    JSON.parse(response.body)
  end

  def auth_header(u)
    token = with_tenant(u.tenant) { Iam::TokenIssuer.issue(u)[:access_token] }
    { "Authorization" => "Bearer #{token}" }
  end

  describe "GET /api/v1/audit_logs" do
    it "lists tenant-scoped audit logs for an admin" do
      create(:audit_log, tenant: tenant, user: admin, event_type: "login.success")

      get "/api/v1/audit_logs", headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(json).to include("data", "meta")
      expect(json["data"].first["event_type"]).to eq("login.success")
    end

    it "filters by event_type" do
      create(:audit_log, tenant: tenant, user: admin, event_type: "login.success")
      create(:audit_log, tenant: tenant, user: admin, event_type: "login.failure")

      get "/api/v1/audit_logs", params: { event_type: "login.failure" }, headers: auth_header(admin)

      expect(json["data"].map { |l| l["event_type"] }.uniq).to eq(["login.failure"])
    end

    it "does not expose another tenant's logs" do
      other = create(:tenant, slug: "other-#{SecureRandom.hex(3)}")
      other_user = with_tenant(other) { create(:user, tenant: other, status: "active", role: "teacher") }
      create(:audit_log, tenant: other, user: other_user, event_type: "login.success")

      get "/api/v1/audit_logs", headers: auth_header(admin)

      expect(json["data"]).to be_empty
    end

    it "forbids a teacher (403)" do
      get "/api/v1/audit_logs", headers: auth_header(teacher)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "GET /api/v1/audit_logs.csv" do
    it "streams a CSV export for an admin" do
      create(:audit_log, tenant: tenant, user: admin, event_type: "login.success")

      get "/api/v1/audit_logs.csv", headers: auth_header(admin)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.body).to include("timestamp,user_email,event_type")
    end
  end
end
