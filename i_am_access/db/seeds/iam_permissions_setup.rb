# frozen_string_literal: true

# Self-contained RBAC seed used by the test suite. Creates the four roles and
# the full permission grid (idempotently), then wires role_permissions. Unlike
# db/seeds/iam_permissions.rb this does NOT assume the roles already exist.

module Iam
  module RbacSeed
    ROLE_DEFS = {
      "platform_admin"         => "Manages the whole platform across all tenants.",
      "tenant_admin"           => "Administers a single tenant.",
      "scheduling_coordinator" => "Coordinates substitute scheduling within a tenant.",
      "teacher"                => "A teacher who can report absences."
    }.freeze

    def self.grant(role, resource, action, scope)
      permission = Iam::Permission.find_or_create_by!(
        resource: resource, action: action, scope: scope
      ) do |p|
        p.description = "#{action} #{resource} (#{scope})"
      end
      Iam::RolePermission.find_or_create_by!(role: role, permission: permission)
      permission
    end

    def self.call
      roles = {}
      ROLE_DEFS.each do |name, description|
        roles[name] = Iam::Role.find_or_create_by!(name: name) { |r| r.description = description }
      end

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

      roles
    end
  end
end

Iam::RbacSeed.call
