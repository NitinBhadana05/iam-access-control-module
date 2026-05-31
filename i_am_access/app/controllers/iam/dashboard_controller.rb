# frozen_string_literal: true

module Iam
  # Tenant-scoped dashboard summary counters.
  class DashboardController < BaseController
    # GET /api/v1/dashboard/summary
    def summary
      authorize!("user", "read")

      tenant_id = Current.tenant.id
      day_start = Time.zone.now.beginning_of_day

      users = Iam::User.where(tenant_id: tenant_id)

      render json: {
        total_users: users.count,
        active_today: users.where("last_login_at >= ?", day_start).count,
        absences_today: 0, # stub: owned by the scheduling engine module
        failed_logins_24h: failed_logins_24h(tenant_id),
        users_by_role: users_by_role(tenant_id)
      }, status: :ok
    end

    private

    def failed_logins_24h(tenant_id)
      Iam::AuditLog
        .where(tenant_id: tenant_id, event_type: "login.failure")
        .where("occurred_at >= ?", 24.hours.ago)
        .count
    end

    # => { "teacher" => 12, "tenant_admin" => 2, ... }
    def users_by_role(tenant_id)
      Iam::UserRole
        .joins(:user, :role)
        .where(users: { tenant_id: tenant_id })
        .group("#{Iam::Role.table_name}.name")
        .count
    end
  end
end
