# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Iam mailer jobs", type: :job do
  let(:tenant) { create(:tenant) }
  let(:user) { with_tenant(tenant) { create(:user, tenant: tenant, role: "teacher", email: "mailee@example.com") } }

  before { ActionMailer::Base.deliveries.clear }

  describe Iam::AccountActivationMailerJob do
    it "BUG-3 regression: delivers the invitation email with the raw token" do
      raw = SecureRandom.urlsafe_base64(48)

      expect do
        described_class.perform_now(user_id: user.id, raw_invite_token: raw)
      end.to change { ActionMailer::Base.deliveries.size }.by(1)

      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq([user.email])
      expect(mail.body.encoded).to include(raw)
    end
  end

  describe Iam::PasswordResetMailerJob do
    it "BUG-4 regression: delivers the password-reset email with the raw token" do
      raw = SecureRandom.urlsafe_base64(48)

      expect do
        described_class.perform_now(user_id: user.id, raw_reset_token: raw)
      end.to change { ActionMailer::Base.deliveries.size }.by(1)

      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq([user.email])
      expect(mail.body.encoded).to include(raw)
    end
  end
end
