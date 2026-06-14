# frozen_string_literal: true

require "rails_helper"

# End-to-end: a newly-invited (email-unverified) user activates their account by
# consuming the emailed set-password token, and can then log in.
RSpec.describe "Iam account activation (signup -> verify email -> activate)", type: :request do
  let(:tenant) { create(:tenant, slug: "activate-#{SecureRandom.hex(3)}") }
  let(:new_password) { "BrandNewPass123!" }

  let(:invited_user) do
    with_tenant(tenant) do
      create(:user, tenant: tenant, status: "invited", role: "teacher", email: "verify@example.com")
    end
  end

  # Mirrors what UsersController#create does: issue a set-password token and keep
  # the raw value (only the digest is stored).
  let(:raw_token) do
    raw, = with_tenant(tenant) { Iam::PasswordResetToken.issue(invited_user) }
    raw
  end

  def json
    JSON.parse(response.body)
  end

  it "activates the invited user when they set their password via the emailed token" do
    expect(invited_user.status).to eq("invited")

    put "/api/v1/auth/password_reset/#{raw_token}", params: { password: new_password }

    expect(response).to have_http_status(:ok)
    expect(json["status"]).to eq("account_activated")
    expect(Iam::User.unscoped { Iam::User.find(invited_user.id) }.status).to eq("active")
  end

  it "lets the now-active user log in with their new password" do
    put "/api/v1/auth/password_reset/#{raw_token}", params: { password: new_password }
    expect(response).to have_http_status(:ok)

    post "/api/v1/auth/login",
         params: { email: invited_user.email, password: new_password, tenant_slug: tenant.slug }

    expect(response).to have_http_status(:ok)
    expect(json).to include("access_token", "refresh_token")
  end

  it "records an account.activated audit event (not password.reset) for an invited user" do
    expect do
      put "/api/v1/auth/password_reset/#{raw_token}", params: { password: new_password }
    end.to have_enqueued_job(Iam::AuditWriterJob).with(hash_including(event_type: "account.activated"))
  end
end
