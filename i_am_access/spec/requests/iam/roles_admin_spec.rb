# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Roles & Permissions admin API", type: :request do
  let(:tenant) { create(:tenant, slug: "roleadmin-#{SecureRandom.hex(3)}") }
  let(:platform_admin) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "platform_admin") }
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

  describe "GET /api/v1/roles" do
    it "lists roles for a permitted user" do
      get "/api/v1/roles", headers: auth_header(platform_admin)
      expect(response).to have_http_status(:ok)
      expect(json["data"].map { |r| r["name"] }).to include("tenant_admin", "teacher")
    end
  end

  describe "POST /api/v1/roles" do
    it "creates and persists a new role" do
      name = "auditor_#{SecureRandom.hex(3)}"

      post "/api/v1/roles", params: { name: name, description: "Read-only auditor" },
                            headers: auth_header(platform_admin)

      expect(response).to have_http_status(:created)
      expect(json["name"]).to eq(name)
      expect(Iam::Role.exists?(name: name)).to be(true)
    end

    it "forbids a non-admin (403)" do
      post "/api/v1/roles", params: { name: "x_#{SecureRandom.hex(2)}" }, headers: auth_header(teacher)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "permission grant / revoke" do
    it "grants then revokes a permission on a role, updating the live grid" do
      role = Iam::Role.create!(name: "grantee_#{SecureRandom.hex(3)}")
      permission = Iam::Permission.find_or_create_by!(resource: "absence", action: "read", scope: "same_tenant")

      post "/api/v1/roles/#{role.id}/permissions",
           params: { permission_id: permission.id }, headers: auth_header(platform_admin)
      expect(response).to have_http_status(:ok)
      expect(Iam::PermissionChecker.allowed?([role.name], "absence", "read")).to be(true)

      delete "/api/v1/roles/#{role.id}/permissions/#{permission.id}", headers: auth_header(platform_admin)
      expect(response).to have_http_status(:ok)
      expect(Iam::PermissionChecker.allowed?([role.name], "absence", "read")).to be(false)
    end
  end

  describe "GET /api/v1/permissions" do
    it "lists the permission catalogue for a permitted user" do
      get "/api/v1/permissions", headers: auth_header(platform_admin)
      expect(response).to have_http_status(:ok)
      expect(json["data"]).to be_an(Array)
      expect(json["data"].first).to include("resource", "action", "scope")
    end

    it "forbids a teacher (403)" do
      get "/api/v1/permissions", headers: auth_header(teacher)
      expect(response).to have_http_status(:forbidden)
    end
  end
end
