# frozen_string_literal: true

module Iam
  # Current user's in-app notifications. A user may only see and mutate their
  # own notifications; the tenant scope provides defence in depth.
  class NotificationsController < BaseController
    # GET /api/v1/notifications
    def index
      scope = own_notifications.order(created_at: :desc)
      scope = scope.where(read_at: nil) if params[:unread].to_s == "true"

      records, meta = paginate(scope)

      render json: {
        data: Iam::NotificationSerializer.collection(records),
        meta: meta
      }, status: :ok
    end

    # PUT /api/v1/notifications/:id  -> mark read
    def update
      notification = own_notifications.find(params[:id])

      if notification.read_at.nil?
        if notification.respond_to?(:mark_read!)
          notification.mark_read!
        else
          notification.update!(read_at: Time.current)
        end
      end

      render json: Iam::NotificationSerializer.call(notification), status: :ok
    end

    private

    def own_notifications
      Iam::Notification.where(tenant_id: Current.tenant.id, user_id: Current.user.id)
    end
  end
end
