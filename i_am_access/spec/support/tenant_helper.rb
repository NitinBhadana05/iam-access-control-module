# frozen_string_literal: true

# Test helpers for running code within a tenant context. Mirrors the model-side
# Iam::TenantScoped.with_tenant but is available to every example group.
module TenantHelper
  # Run a block with `tenant` as the active tenant, restoring the previous
  # tenant afterwards (on return AND on exception).
  def with_tenant(tenant)
    previous = Current.tenant
    Current.tenant = tenant
    yield
  ensure
    Current.tenant = previous
  end

  # Ensure the four RBAC roles exist and return them keyed by name. Idempotent.
  def rbac_roles
    Iam::RbacSeed.call
  end

  # Convenience: fetch (creating if needed) a role by name.
  def role_named(name)
    Iam::Role.find_or_create_by!(name: name.to_s)
  end
end
