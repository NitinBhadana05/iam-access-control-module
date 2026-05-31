# frozen_string_literal: true

module Iam
  # Plain serializer for Iam::Notification.
  module NotificationSerializer
    module_function

    # @param notification [Iam::Notification]
    # @return [Hash]
    def call(notification)
      return nil if notification.nil?

      {
        id: notification.id,
        kind: notification.kind,
        title: notification.title,
        body: notification.body,
        read: !notification.read_at.nil?,
        read_at: notification.read_at&.iso8601,
        created_at: notification.created_at&.iso8601
      }
    end

    def collection(notifications)
      notifications.map { |n| call(n) }
    end
  end
end
