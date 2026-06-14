# frozen_string_literal: true

# ---------------------------------------------------------------------------
# Idempotent seed data for the IAM module.
#
#   bin/rails db:seed
#
# Seeds:
#   * 4 roles (platform_admin, tenant_admin, scheduling_coordinator, teacher)
#   * the RBAC permission grid + role_permissions wiring
#   * a 'system' tenant and a demo tenant 'stmarys-school'
#   * a tenant_admin user (priya@stmarys-school.in / Password123!) + teachers
#
# All operations use find_or_create_by so re-running is safe.
# ---------------------------------------------------------------------------

# --- Roles -----------------------------------------------------------------
ROLE_DEFS = {
  "platform_admin"        => "Manages the whole platform across all tenants.",
  "tenant_admin"          => "Administers a single tenant: users, roles, settings.",
  "scheduling_coordinator" => "Coordinates substitute scheduling within a tenant.",
  "teacher"               => "A teacher who can report absences and view their data."
}.freeze

roles = {}
ROLE_DEFS.each do |name, description|
  role = Iam::Role.find_or_create_by!(name: name) do |r|
    r.description = description
  end
  role.update!(description: description) if role.description != description
  roles[name] = role
end

# --- Permission + grant helper ---------------------------------------------
# grant(role, resource, action, scope) finds-or-creates the permission and
# wires it to the role via role_permissions (idempotently).
def grant(role, resource, action, scope)
  permission = Iam::Permission.find_or_create_by!(
    resource: resource, action: action, scope: scope
  ) do |p|
    p.description = "#{action} #{resource} (#{scope})"
  end

  Iam::RolePermission.find_or_create_by!(role: role, permission: permission)
  permission
end

# --- Permission grid -------------------------------------------------------
platform_admin = roles["platform_admin"]
tenant_admin   = roles["tenant_admin"]
coordinator    = roles["scheduling_coordinator"]
teacher        = roles["teacher"]

# platform_admin: full cross-tenant control.
%w[read create update delete].each do |action|
  grant(platform_admin, "user", action, "any_tenant")
end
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

# tenant_admin: full control within their own tenant.
%w[read create update delete].each do |action|
  grant(tenant_admin, "user", action, "same_tenant")
end
grant(tenant_admin, "role", "read", "same_tenant")
grant(tenant_admin, "audit_log", "read", "same_tenant")
grant(tenant_admin, "audit_log", "export", "same_tenant")
grant(tenant_admin, "notification", "read", "same_tenant")

# scheduling_coordinator: manages absences/scheduling within their tenant.
grant(coordinator, "user", "read", "same_tenant")
grant(coordinator, "role", "read", "same_tenant")
grant(coordinator, "absence", "read", "same_tenant")
grant(coordinator, "absence", "create", "same_tenant")
grant(coordinator, "absence", "approve", "same_tenant")
grant(coordinator, "notification", "read", "same_tenant")

# teacher: can report and view their own absences.
grant(teacher, "absence", "read", "same_tenant")
grant(teacher, "absence", "create", "same_tenant")
grant(teacher, "notification", "read", "same_tenant")

# --- Tenants ---------------------------------------------------------------
system_tenant = Iam::Tenant.find_or_create_by!(slug: "system") do |t|
  t.name = "System"
  t.status = "active"
  t.timezone = "Asia/Kolkata"
end

demo_tenant = Iam::Tenant.find_or_create_by!(slug: "stmarys-school") do |t|
  t.name = "St. Mary's School"
  t.status = "active"
  t.timezone = "Asia/Kolkata"
end

# --- Users -----------------------------------------------------------------
# Helper to create a user with a role inside a given tenant. Uses the
# TenantScoped `with_tenant` if available, otherwise writes tenant_id directly.
def seed_user!(tenant:, email:, full_name:, password:, role:, status: "active")
  user = Iam::User.unscoped.find_or_initialize_by(tenant_id: tenant.id, email: email)
  user.full_name = full_name
  user.status = status
  user.password = password if user.new_record? || user.password_digest.blank?
  user.save!

  Iam::UserRole.find_or_create_by!(user_id: user.id, role_id: role.id)
  user
end

# Platform admin lives in the system tenant.
seed_user!(
  tenant: system_tenant,
  email: "ops@netgym.com",
  full_name: "Platform Operator",
  password: "Password123!",
  role: platform_admin
)

# Demo tenant admin.
seed_user!(
  tenant: demo_tenant,
  email: "priya@stmarys-school.in",
  full_name: "Priya Sharma",
  password: "Password123!",
  role: tenant_admin
)

# Demo scheduling coordinator.
seed_user!(
  tenant: demo_tenant,
  email: "coordinator@stmarys-school.in",
  full_name: "Rahul Menon",
  password: "Password123!",
  role: coordinator
)

# A few teachers.
[
  ["asha@stmarys-school.in",  "Asha Nair"],
  ["vikram@stmarys-school.in", "Vikram Rao"],
  ["meera@stmarys-school.in", "Meera Iyer"]
].each do |email, full_name|
  seed_user!(
    tenant: demo_tenant,
    email: email,
    full_name: full_name,
    password: "Password123!",
    role: teacher
  )
end

puts "Seed complete:"
puts "  roles:       #{Iam::Role.count}"
puts "  permissions: #{Iam::Permission.count}"
puts "  tenants:     #{Iam::Tenant.count}"
puts "  users:       #{Iam::User.unscoped.count}"
