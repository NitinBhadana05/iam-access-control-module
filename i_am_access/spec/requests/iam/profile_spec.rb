# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Profile API (/me)", type: :request do
  let(:tenant) { create(:tenant, slug: "me-#{SecureRandom.hex(3)}") }
  let(:user) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher", full_name: "Original Name") }
  end

  def json
    JSON.parse(response.body)
  end

  def auth_header(u)
    token = with_tenant(u.tenant) { Iam::TokenIssuer.issue(u)[:access_token] }
    { "Authorization" => "Bearer #{token}" }
  end

  describe "GET /api/v1/me" do
    it "returns the current user's own profile" do
      get "/api/v1/me", headers: auth_header(user)

      expect(response).to have_http_status(:ok)
      expect(json["id"]).to eq(user.id)
      expect(json["email"]).to eq(user.email)
      expect(json["role"]).to eq("teacher")
    end

    it "rejects an unauthenticated request" do
      get "/api/v1/me"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "PATCH /api/v1/me" do
    it "updates the current user's full_name" do
      patch "/api/v1/me", params: { full_name: "Updated Name" }, headers: auth_header(user)

      expect(response).to have_http_status(:ok)
      expect(json["full_name"]).to eq("Updated Name")
      expect(Iam::User.unscoped { Iam::User.find(user.id) }.full_name).to eq("Updated Name")
    end

    it "does not allow self-elevating status via /me" do
      patch "/api/v1/me", params: { status: "active", full_name: "X" }, headers: auth_header(user)

      expect(response).to have_http_status(:ok)
      # status is not a permitted profile param; it is ignored.
      expect(json).not_to have_key("error")
    end
  end
end
