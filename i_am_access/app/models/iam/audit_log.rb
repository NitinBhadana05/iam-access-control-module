# frozen_string_literal: true

module Iam
  # Append-only audit trail. Deliberately NOT tenant-default-scoped: it carries
  # a tenant_id column but is queried by admins via an explicit tenant filter
  # and written by background workers (Iam::AuditWriterJob) that may operate
  # outside a tenant request context.
  #
  # Append-only enforcement: updates and destroys raise ActiveRecord::ReadOnlyRecord.
  class AuditLog < ApplicationRecord
    belongs_to :tenant, class_name: "Iam::Tenant"
    belongs_to :user, class_name: "Iam::User", optional: true

    validates :event_type, presence: true, length: { maximum: 60 }
    validates :occurred_at, presence: true

    before_update :raise_read_only
    before_destroy :raise_read_only

    # Persisted records are read-only (append-only log). New records still save.
    def readonly?
      persisted?
    end

    # Append an audit entry. Safe to call from background workers without a
    # tenant in scope (this model is not tenant-default-scoped). Identifiers are
    # passed as foreign-key ids (tenant_id/user_id) so no association load is
    # required on the worker. `occurred_at` defaults to now when not supplied.
    def self.record!(event_type:, tenant_id:, user_id: nil, ip_address: nil, user_agent: nil,
                     metadata: {}, occurred_at: nil)
      create!(
        event_type: event_type,
        tenant_id: tenant_id,
        user_id: user_id,
        ip_address: ip_address,
        user_agent: user_agent,
        metadata: metadata || {},
        occurred_at: occurred_at || Time.current
      )
    end

    private

    def raise_read_only
      raise ActiveRecord::ReadOnlyRecord, "Iam::AuditLog is append-only"
    end
  end
end
