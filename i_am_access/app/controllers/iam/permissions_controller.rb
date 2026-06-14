# frozen_string_literal: true

module Iam
  # Read-only catalogue of the RBAC permissions, used when wiring permissions to
  # roles via RolesController#grant_permission. Global (not tenant-scoped); the
  # `permission:read` permission is held by platform_admin.
  class PermissionsController < BaseController
    # GET /api/v1/permissions
    def index
      authorize!("permission", "read")

      permissions = Iam::Permission.order(:resource, :action, :scope)

      render json: {
        data: permissions.map do |perm|
          {
            id: perm.id,
            resource: perm.resource,
            action: perm.action,
            scope: perm.scope,
            description: perm.description
          }
        end
      }, status: :ok
    end
  end
end
