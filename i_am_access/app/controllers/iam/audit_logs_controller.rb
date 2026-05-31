# frozen_string_literal: true

require "csv"

module Iam
  # Read + export of the append-only audit trail. Always scoped to the current
  # tenant. JSON is paginated; the :csv format streams the full filtered set.
  class AuditLogsController < BaseController
    include ActionController::Live

    # GET /api/v1/audit_logs(.csv)
    def index
      respond_to do |format|
        format.json do
          authorize!("audit_log", "read")
          scope = filtered_logs.order(occurred_at: :desc).preload(:user)
          records, meta = paginate(scope)
          render json: {
            data: Iam::AuditLogSerializer.collection(records),
            meta: meta
          }, status: :ok
        end

        format.csv do
          authorize!("audit_log", "export")
          stream_logs_csv(filtered_logs.order(occurred_at: :desc).preload(:user))
        end
      end
    end

    private

    def filtered_logs
      scope = Iam::AuditLog.where(tenant_id: Current.tenant.id)
      scope = scope.where(user_id: params[:user_id]) if params[:user_id].present?
      scope = scope.where(event_type: params[:event_type]) if params[:event_type].present?
      scope = scope.where("occurred_at >= ?", parse_time(params[:from])) if params[:from].present?
      scope = scope.where("occurred_at <= ?", parse_time(params[:to])) if params[:to].present?
      scope
    end

    def parse_time(value)
      Time.zone.parse(value.to_s)
    rescue ArgumentError, TypeError
      nil
    end

    def stream_logs_csv(scope)
      response.headers["Content-Type"] = "text/csv; charset=utf-8"
      response.headers["Content-Disposition"] = %(attachment; filename="audit_logs.csv")
      response.headers["Last-Modified"] = Time.current.httpdate

      writer = response.stream
      writer.write(CSV.generate_line(%w[timestamp user_email event_type ip_address metadata]))

      scope.find_each do |log|
        writer.write(CSV.generate_line([
          log.occurred_at&.iso8601,
          log.user&.email,
          log.event_type,
          log.ip_address&.to_s,
          (log.metadata || {}).to_json
        ]))
      end
    ensure
      response.stream.close
    end
  end
end
