# frozen_string_literal: true

module Iam
  # RBAC role administration. Listing is available to any role granted
  # `role:read`; mutation (create/update and permission grant/revoke) requires
  # the global `role:create` / `role:update` permissions held by platform_admin.
  #
  # Roles and permissions are global (not tenant-scoped), so any mutation rebuilds
  # the in-memory PermissionChecker grid so authorization decisions stay current.
  class RolesController < BaseController
    # GET /api/v1/roles
    def index
      authorize!("role", "read")

      roles = Iam::Role.order(:name)

      render json: { data: roles.map { |role| serialize_role(role) } }, status: :ok
    end

    # POST /api/v1/roles
    def create
      authorize!("role", "create")

      role = Iam::Role.create!(name: role_params[:name], description: role_params[:description])
      Iam::PermissionChecker.reload!

      audit!("role.created", role_id: role.id, name: role.name)
      render json: serialize_role(role), status: :created
    end

    # PATCH /api/v1/roles/:id
    def update
      authorize!("role", "update")

      role = Iam::Role.find(params[:id])
      role.update!(role_params.slice(:description))

      audit!("role.updated", role_id: role.id, name: role.name)
      render json: serialize_role(role), status: :ok
    end

    # POST /api/v1/roles/:id/permissions  body: { permission_id }
    def grant_permission
      authorize!("role", "update")

      role = Iam::Role.find(params[:id])
      permission = Iam::Permission.find(params[:permission_id])

      Iam::RolePermission.find_or_create_by!(role: role, permission: permission)
      Iam::PermissionChecker.reload!

      audit!("permission.granted", role_id: role.id, permission_id: permission.id)
      render json: serialize_role(role.reload), status: :ok
    end

    # DELETE /api/v1/roles/:id/permissions/:permission_id
    def revoke_permission
      authorize!("role", "update")

      role = Iam::Role.find(params[:id])
      Iam::RolePermission.where(role_id: role.id, permission_id: params[:permission_id]).delete_all
      Iam::PermissionChecker.reload!

      audit!("permission.revoked", role_id: role.id, permission_id: params[:permission_id])
      render json: serialize_role(role.reload), status: :ok
    end

    private

    def role_params
      params.permit(:name, :description).tap { |p| p.require(:name) if action_name == "create" }
    end

    def serialize_role(role)
      {
        id: role.id,
        name: role.name,
        description: role.description,
        permissions: role.permissions.map do |perm|
          { id: perm.id, resource: perm.resource, action: perm.action, scope: perm.scope }
        end
      }
    end
  end
end
