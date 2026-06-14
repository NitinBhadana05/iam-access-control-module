module Iam
  # Writes a single append-only audit log entry.
  #
  # Audit logs are intentionally NOT tenant-default-scoped (Iam::AuditLog does
  # not include Iam::TenantScoped) because they must be writable from background
  # workers and security-relevant flows where Current.tenant may not be set.
  # The tenant association is therefore passed explicitly as +tenant_id+.
  #
  # Runs on the :critical queue so audit data is never starved behind regular
  # work.
  class AuditWriterJob < ApplicationJob
    queue_as :critical

    def perform(event_type:, tenant_id:, user_id: nil, ip_address: nil, user_agent: nil,
                metadata: {}, occurred_at: nil)
      Iam::AuditLog.record!(
        event_type: event_type,
        tenant_id: tenant_id,
        user_id: user_id,
        ip_address: ip_address,
        user_agent: user_agent,
        metadata: metadata || {},
        occurred_at: occurred_at
      )
    end
  end
end
