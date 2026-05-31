module Iam
  # Creates an in-app notification for a user.
  #
  # Notifications ARE tenant-scoped (Iam::Notification includes
  # Iam::TenantScoped). Because background workers do not inherit the request's
  # Current.tenant, we follow the "explicit tenant setting at the worker entry
  # point" convention (report 10.6.1): resolve the tenant, then wrap the
  # tenant-scoped write in `with_tenant` so the default scope is satisfied and
  # Current.tenant is restored afterwards.
  class NotificationDispatchJob < ApplicationJob
    queue_as :default

    def perform(tenant_id:, user_id:, kind:, title:, body:)
      tenant = Iam::Tenant.find(tenant_id)

      Iam::Notification.with_tenant(tenant) do
        Iam::Notification.create!(
          tenant_id: tenant.id,
          user_id: user_id,
          kind: kind,
          title: title,
          body: body
        )
      end
    end
  end
end
