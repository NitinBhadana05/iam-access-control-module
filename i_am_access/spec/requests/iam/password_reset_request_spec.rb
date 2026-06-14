# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam password-reset request", type: :request do
  let(:tenant) { create(:tenant, slug: "pwreset-#{SecureRandom.hex(3)}") }
  let!(:user) do
    with_tenant(tenant) { create(:user, tenant: tenant, status: "active", role: "teacher", email: "reset@example.com") }
  end

  describe "POST /api/v1/auth/password_reset" do
    it "BUG-4 regression: issues a reset token and enqueues the mailer job with it" do
      expect do
        post "/api/v1/auth/password_reset", params: { email: user.email, tenant_slug: tenant.slug }
      end.to have_enqueued_job(Iam::PasswordResetMailerJob)
        .with(hash_including(:user_id, :raw_reset_token))

      expect(response).to have_http_status(:no_content)
      token_count = Iam::PasswordResetToken.unscoped { Iam::PasswordResetToken.where(user_id: user.id).count }
      expect(token_count).to eq(1)
    end

    it "still returns 204 (no enumeration) and enqueues nothing for an unknown email" do
      expect do
        post "/api/v1/auth/password_reset", params: { email: "ghost@example.com", tenant_slug: tenant.slug }
      end.not_to have_enqueued_job(Iam::PasswordResetMailerJob)

      expect(response).to have_http_status(:no_content)
    end
  end
end
