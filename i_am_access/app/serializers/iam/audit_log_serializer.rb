# frozen_string_literal: true

module Iam
  # Plain serializer for Iam::AuditLog.
  module AuditLogSerializer
    module_function

    # @param log [Iam::AuditLog]
    # @return [Hash]
    def call(log)
      return nil if log.nil?

      {
        id: log.id,
        event_type: log.event_type,
        user_id: log.user_id,
        user_email: user_email(log),
        ip_address: log.ip_address&.to_s,
        user_agent: log.user_agent,
        metadata: log.metadata || {},
        occurred_at: log.occurred_at&.iso8601
      }
    end

    def collection(logs)
      logs.map { |l| call(l) }
    end

    # Avoids an N+1 when the :user association is preloaded; otherwise falls back
    # to a metadata-embedded email if present.
    def user_email(log)
      if log.respond_to?(:user) && log.association(:user).loaded?
        log.user&.email
      else
        (log.metadata || {})["email"] || (log.metadata || {})[:email]
      end
    end
  end
end
