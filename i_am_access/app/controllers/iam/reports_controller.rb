# frozen_string_literal: true

module Iam
  # Security reporting derived from the audit trail. Scoped to the current
  # tenant; admins only.
  class ReportsController < BaseController
    WINDOW = 30.days
    SUSPICIOUS_IP_THRESHOLD = 5

    # GET /api/v1/reports/failed_logins
    def failed_logins
      authorize!("audit_log", "read")

      tenant_id = Current.tenant.id
      since = WINDOW.ago

      failures = Iam::AuditLog
                 .where(tenant_id: tenant_id, event_type: "login.failure")
                 .where("occurred_at >= ?", since)

      total_failed = failures.count
      per_user = per_user_breakdown(failures)
      suspicious_ips = suspicious_ips(failures)

      render json: {
        window_days: (WINDOW / 1.day).to_i,
        summary: {
          total_failed: total_failed,
          unique_users: per_user.length,
          accounts_locked: accounts_locked(tenant_id, since),
          suspicious_ips: suspicious_ips.length
        },
        suspicious_ips: suspicious_ips,
        per_user: per_user
      }, status: :ok
    end

    private

    # [{ user_id:, count:, last_failed_at: }, ...]
    def per_user_breakdown(failures)
      counts = failures.where.not(user_id: nil).group(:user_id).count
      last_seen = failures.where.not(user_id: nil).group(:user_id).maximum(:occurred_at)

      counts.map do |user_id, count|
        {
          user_id: user_id,
          count: count,
          last_failed_at: last_seen[user_id]&.iso8601
        }
      end.sort_by { |row| -row[:count] }
    end

    # IPs with >= SUSPICIOUS_IP_THRESHOLD failures in the window.
    def suspicious_ips(failures)
      failures
        .where.not(ip_address: nil)
        .group(:ip_address)
        .count
        .select { |_ip, count| count >= SUSPICIOUS_IP_THRESHOLD }
        .map { |ip, count| { ip_address: ip.to_s, count: count } }
        .sort_by { |row| -row[:count] }
    end

    def accounts_locked(tenant_id, since)
      Iam::AuditLog
        .where(tenant_id: tenant_id, event_type: "account.locked")
        .where("occurred_at >= ?", since)
        .distinct
        .count(:user_id)
    end
  end
end
