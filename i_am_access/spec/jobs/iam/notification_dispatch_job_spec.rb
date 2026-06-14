# frozen_string_literal: true

require "rails_helper"

RSpec.describe Iam::NotificationDispatchJob, type: :job do
  let(:tenant) { create(:tenant) }
  let(:user) { with_tenant(tenant) { create(:user, tenant: tenant, role: "teacher") } }

  describe "#perform" do
    it "creates a tenant-scoped notification for the user" do
      expect do
        described_class.perform_now(
          tenant_id: tenant.id,
          user_id: user.id,
          kind: "account.invited",
          title: "Welcome",
          body: "You have been invited."
        )
      end.to change { Iam::Notification.unscoped.count }.by(1)

      notif = Iam::Notification.unscoped.last
      expect(notif.tenant_id).to eq(tenant.id)
      expect(notif.user_id).to eq(user.id)
      expect(notif.kind).to eq("account.invited")
    end
  end
end
