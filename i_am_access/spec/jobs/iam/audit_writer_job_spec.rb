# frozen_string_literal: true

require "rails_helper"

RSpec.describe Iam::AuditWriterJob, type: :job do
  let(:tenant) { create(:tenant) }
  let(:user) { with_tenant(tenant) { create(:user, tenant: tenant, role: "teacher") } }

  describe "#perform" do
    it "BUG-2 regression: persists an audit log from the controller's kwargs" do
      expect do
        described_class.perform_now(
          event_type: "login.success",
          tenant_id: tenant.id,
          user_id: user.id,
          ip_address: "203.0.113.5",
          user_agent: "RSpec",
          metadata: { "email" => user.email },
          occurred_at: Time.current.iso8601
        )
      end.to change(Iam::AuditLog, :count).by(1)

      log = Iam::AuditLog.last
      expect(log.event_type).to eq("login.success")
      expect(log.tenant_id).to eq(tenant.id)
      expect(log.user_id).to eq(user.id)
      expect(log.ip_address.to_s).to eq("203.0.113.5")
      expect(log.user_agent).to eq("RSpec")
      expect(log.metadata["email"]).to eq(user.email)
    end

    it "defaults occurred_at to now when omitted" do
      described_class.perform_now(event_type: "system.event", tenant_id: tenant.id)
      expect(Iam::AuditLog.last.occurred_at).to be_present
    end
  end
end
