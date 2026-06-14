# frozen_string_literal: true

module Iam
  # Base controller for the entire IAM module. All concrete controllers inherit
  # from this and therefore get, for free:
  #
  #   * request id assignment (Current.request_id)
  #   * Bearer-token authentication (sets Current.user)
  #   * tenant resolution from the JWT (sets Current.tenant)
  #   * structured request logging + audit enqueueing
  #   * a uniform error -> HTTP mapping for every Iam::Errors class
  #   * `authorize!`, `paginate`, `render_error`, `audit!`, `current_user` helpers
  #
  # Authentication can be skipped per-action in subclasses via
  # `skip_before_action :authenticate_request, only: %i[...]` (and, where the
  # tenant is resolved differently, `:set_current_tenant`).
  class BaseController < ActionController::API
    # ActionController::API omits MimeResponds; the users/audit_logs index
    # actions need `respond_to`/format negotiation for their JSON + CSV exports.
    include ActionController::MimeResponds
    include Iam::Concerns::Paginatable

    before_action :set_request_id
    before_action :authenticate_request
    before_action :set_current_tenant

    after_action :write_request_log

    # ----- Error mapping -----------------------------------------------------
    rescue_from Iam::Errors::Unauthorized do |_e|
      render_error("unauthorized", :unauthorized)
    end

    rescue_from Iam::Errors::InvalidToken do |_e|
      render_error("invalid_token", :unauthorized)
    end

    rescue_from Iam::Errors::ExpiredToken do |_e|
      render_error("token_expired", :unauthorized)
    end

    rescue_from Iam::Errors::Forbidden do |_e|
      render_error("forbidden", :forbidden)
    end

    rescue_from Iam::Errors::AccountLocked do |_e|
      render_error("account_locked", :locked, { retry_after: 1800 })
    end

    rescue_from Iam::Errors::TenantNotSet do |_e|
      render_error("tenant_context_missing", :internal_server_error)
    end

    rescue_from ActiveRecord::RecordNotFound do |_e|
      render_error("not_found", :not_found)
    end

    rescue_from ActiveRecord::RecordInvalid do |e|
      render_error("validation_failed", :unprocessable_entity, validation_details(e.record))
    end

    rescue_from ActionController::ParameterMissing do |e|
      render_error("validation_failed", :unprocessable_entity, { param: e.param })
    end

    private

    # ----- before_action chain ----------------------------------------------

    def set_request_id
      Current.request_id = request.request_id || SecureRandom.uuid
    end

    # Extract & verify the Bearer token, then load + validate the user.
    def authenticate_request
      token = bearer_token
      raise Iam::Errors::Unauthorized, "missing bearer token" if token.blank?

      @jwt_payload = Iam::TokenVerifier.verify(token)

      user = Iam::User.unscoped { Iam::User.find_by(id: @jwt_payload["sub"] || @jwt_payload[:sub]) }
      raise Iam::Errors::Unauthorized, "inactive or unknown user" unless user&.active?

      Current.user = user
    end

    # Resolve the tenant from the JWT payload and ensure it is active.
    def set_current_tenant
      tenant_id = @jwt_payload && (@jwt_payload["tenant_id"] || @jwt_payload[:tenant_id])
      tenant = Iam::Tenant.find_by(id: tenant_id)
      raise Iam::Errors::Unauthorized, "tenant unavailable" unless tenant&.status == "active"

      Current.tenant = tenant
    end

    # ----- Authorization -----------------------------------------------------

    # Authorize the current user for (resource, action). On Forbidden, record a
    # permission.denied audit event and re-raise so rescue_from renders 403.
    def authorize!(resource, action)
      Iam::PolicyResolver.authorize!(Current.user, resource, action)
    rescue Iam::Errors::Forbidden => e
      audit!("permission.denied", resource: resource, action: action)
      raise e
    end

    # ----- Helpers -----------------------------------------------------------

    def current_user
      Current.user
    end

    def bearer_token
      header = request.headers["Authorization"] || request.headers["HTTP_AUTHORIZATION"]
      return nil if header.blank?

      match = header.match(/\ABearer\s+(.+)\z/i)
      match && match[1].strip
    end

    # Enqueue an append-only audit log entry for a security-relevant event.
    def audit!(event_type, metadata = {})
      Iam::AuditWriterJob.perform_later(
        tenant_id: Current.tenant&.id,
        user_id: Current.user&.id,
        event_type: event_type,
        ip_address: request.remote_ip,
        user_agent: request.user_agent,
        metadata: (metadata || {}).deep_stringify_keys,
        occurred_at: Time.current.iso8601
      )
    rescue StandardError => e
      # Auditing must never break the request path.
      Rails.logger.error("[audit!] failed to enqueue #{event_type}: #{e.class}: #{e.message}")
    end

    # Uniform error envelope.
    def render_error(code, status, details = nil)
      body = { error: code }
      body[:details] = details if details.present?
      render json: body, status: status
    end

    def validation_details(record)
      return {} unless record.respond_to?(:errors)

      record.errors.messages.transform_values { |msgs| Array(msgs) }
    end

    # ----- Logging -----------------------------------------------------------

    def write_request_log
      Rails.logger.info(
        {
          request_id: Current.request_id,
          tenant_id: Current.tenant&.id,
          user_id: Current.user&.id,
          method: request.request_method,
          path: request.path,
          status: response.status,
          remote_ip: request.remote_ip
        }.to_json
      )
    rescue StandardError => e
      Rails.logger.error("[write_request_log] #{e.class}: #{e.message}")
    end
  end
end
