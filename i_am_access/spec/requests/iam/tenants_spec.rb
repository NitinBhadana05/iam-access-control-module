# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Tenants API", type: :request do
  let(:tenant) { create(:tenant, slug: "host-#{SecureRandom.hex(3)}") }
  let(:platform_admin) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "platform_admin") }
  end
  let(:tenant_admin) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "tenant_admin") }
  end

  def json
    JSON.parse(response.body)
  end

  def auth_header(u)
    token = with_tenant(u.tenant) { Iam::TokenIssuer.issue(u)[:access_token] }
    { "Authorization" => "Bearer #{token}" }
  end

  describe "GET /api/v1/tenants" do
    it "lists tenants for a platform_admin" do
      get "/api/v1/tenants", headers: auth_header(platform_admin)
      expect(response).to have_http_status(:ok)
      expect(json).to include("data", "meta")
    end

    it "forbids a tenant_admin (403)" do
      get "/api/v1/tenants", headers: auth_header(tenant_admin)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "POST /api/v1/tenants" do
    it "creates a new tenant" do
      slug = "new-#{SecureRandom.hex(3)}"

      post "/api/v1/tenants",
           params: { name: "New School", slug: slug, timezone: "Asia/Kolkata" },
           headers: auth_header(platform_admin)

      expect(response).to have_http_status(:created)
      expect(json["slug"]).to eq(slug)
      expect(Iam::Tenant.find_by(slug: slug)).to be_present
    end

    it "rejects an invalid slug with 422" do
      post "/api/v1/tenants",
           params: { name: "Bad", slug: "Invalid Slug!" },
           headers: auth_header(platform_admin)

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "PATCH /api/v1/tenants/:id" do
    it "updates a tenant's status" do
      target = create(:tenant, slug: "target-#{SecureRandom.hex(3)}", status: "active")

      patch "/api/v1/tenants/#{target.id}", params: { status: "suspended" },
                                            headers: auth_header(platform_admin)

      expect(response).to have_http_status(:ok)
      expect(json["status"]).to eq("suspended")
    end
  end
end
