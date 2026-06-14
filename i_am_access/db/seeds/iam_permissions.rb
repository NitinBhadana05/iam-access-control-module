# frozen_string_literal: true

# Optional standalone permission-grid loader.
#
# The canonical permission grid is defined inline in db/seeds.rb. This file is
# provided as a convenience for reloading ONLY the RBAC grid without touching
# tenant/user fixtures, e.g.:
#
#   bin/rails runner "load Rails.root.join('db/seeds/iam_permissions.rb').to_s"
#
# It is idempotent.

def grant(role, resource, action, scope)
  permission = Iam::Permission.find_or_create_by!(
    resource: resource, action: action, scope: scope
  ) do |p|
    p.description = "#{action} #{resource} (#{scope})"
  end
  Iam::RolePermission.find_or_create_by!(role: role, permission: permission)
  permission
end

roles = Iam::Role.where(
  name: %w[platform_admin tenant_admin scheduling_coordinator teacher]
).index_by(&:name)

platform_admin = roles.fetch("platform_admin")
tenant_admin   = roles.fetch("tenant_admin")
coordinator    = roles.fetch("scheduling_coordinator")
teacher        = roles.fetch("teacher")

%w[read create update delete].each { |a| grant(platform_admin, "user", a, "any_tenant") }
grant(platform_admin, "role", "read", "any_tenant")
grant(platform_admin, "role", "create", "any_tenant")
grant(platform_admin, "role", "update", "any_tenant")
grant(platform_admin, "permission", "read", "any_tenant")
grant(platform_admin, "permission", "assign", "any_tenant")
grant(platform_admin, "audit_log", "read", "any_tenant")
grant(platform_admin, "audit_log", "export", "any_tenant")
grant(platform_admin, "tenant", "read", "any_tenant")
grant(platform_admin, "tenant", "create", "any_tenant")
grant(platform_admin, "tenant", "update", "any_tenant")
grant(platform_admin, "notification", "read", "any_tenant")

%w[read create update delete].each { |a| grant(tenant_admin, "user", a, "same_tenant") }
grant(tenant_admin, "role", "read", "same_tenant")
grant(tenant_admin, "audit_log", "read", "same_tenant")
grant(tenant_admin, "audit_log", "export", "same_tenant")
grant(tenant_admin, "notification", "read", "same_tenant")

grant(coordinator, "user", "read", "same_tenant")
grant(coordinator, "role", "read", "same_tenant")
grant(coordinator, "absence", "read", "same_tenant")
grant(coordinator, "absence", "create", "same_tenant")
grant(coordinator, "absence", "approve", "same_tenant")
grant(coordinator, "notification", "read", "same_tenant")

grant(teacher, "absence", "read", "same_tenant")
grant(teacher, "absence", "create", "same_tenant")
grant(teacher, "notification", "read", "same_tenant")
