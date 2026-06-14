# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam Notifications API", type: :request do
  let(:tenant) { create(:tenant, slug: "notif-#{SecureRandom.hex(3)}") }
  let(:user) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }
  end

  def json
    JSON.parse(response.body)
  end

  def auth_header(u)
    token = with_tenant(u.tenant) { Iam::TokenIssuer.issue(u)[:access_token] }
    { "Authorization" => "Bearer #{token}" }
  end

  describe "GET /api/v1/notifications" do
    it "lists only the current user's notifications" do
      mine = with_tenant(tenant) { create(:notification, tenant: tenant, user: user) }
      other = with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }
      with_tenant(tenant) { create(:notification, tenant: tenant, user: other) }

      get "/api/v1/notifications", headers: auth_header(user)

      expect(response).to have_http_status(:ok)
      ids = json["data"].map { |n| n["id"] }
      expect(ids).to eq([mine.id])
    end

    it "filters to unread when unread=true" do
      with_tenant(tenant) { create(:notification, tenant: tenant, user: user, read_at: Time.current) }
      unread = with_tenant(tenant) { create(:notification, tenant: tenant, user: user, read_at: nil) }

      get "/api/v1/notifications", params: { unread: "true" }, headers: auth_header(user)

      expect(json["data"].map { |n| n["id"] }).to eq([unread.id])
    end
  end

  describe "PUT /api/v1/notifications/:id" do
    it "marks a notification as read" do
      notif = with_tenant(tenant) { create(:notification, tenant: tenant, user: user, read_at: nil) }

      put "/api/v1/notifications/#{notif.id}", headers: auth_header(user)

      expect(response).to have_http_status(:ok)
      expect(json["read"]).to be(true)
      expect(notif.reload.read_at).to be_present
    end

    it "returns 404 for another user's notification" do
      other = with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher") }
      notif = with_tenant(tenant) { create(:notification, tenant: tenant, user: other) }

      put "/api/v1/notifications/#{notif.id}", headers: auth_header(user)

      expect(response).to have_http_status(:not_found)
    end
  end
end
