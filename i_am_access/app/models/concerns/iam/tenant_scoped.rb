# frozen_string_literal: true

module Iam
  # Row-scoped multi-tenancy. Including this concern adds a default_scope that
  # restricts every query to the tenant currently held in `Current.tenant`.
  #
  # FAIL CLOSED: if there is no tenant in scope the default_scope raises
  # Iam::Errors::TenantNotSet rather than returning every tenant's rows.
  #
  # Background workers that legitimately need to cross tenant boundaries wrap
  # their work in `Model.unscoped_for_system { ... }`, which bypasses the
  # tenant filter for the duration of the block (per-thread flag).
  module TenantScoped
    extend ActiveSupport::Concern

    # Thread-local flag used to bypass the tenant default scope from within
    # `unscoped_for_system`. Keyed per concern so it is shared across all
    # TenantScoped models on the same thread.
    SYSTEM_BYPASS_KEY = :iam_tenant_scope_bypass

    included do
      default_scope do
        if TenantScoped.system_bypass?
          all
        else
          tenant = Current.tenant
          raise Iam::Errors::TenantNotSet, "Current.tenant is not set" if tenant.nil?

          where(tenant_id: tenant.id)
        end
      end
    end

    # Module-level helpers for the per-thread bypass flag.
    def self.system_bypass?
      Thread.current[SYSTEM_BYPASS_KEY] == true
    end

    class_methods do
      # Run a block with `tenant` as the active tenant, restoring whatever
      # tenant was previously active afterwards. The previous tenant is
      # restored on normal return AND on exception (ensure).
      def with_tenant(tenant)
        previous = Current.tenant
        Current.tenant = tenant
        yield
      ensure
        Current.tenant = previous
      end

      # Run a block with the tenant default scope disabled (e.g. inside a
      # Sidekiq worker that operates across tenants). Restores the previous
      # bypass state on return and on exception.
      def unscoped_for_system
        previous = Thread.current[TenantScoped::SYSTEM_BYPASS_KEY]
        Thread.current[TenantScoped::SYSTEM_BYPASS_KEY] = true
        yield
      ensure
        Thread.current[TenantScoped::SYSTEM_BYPASS_KEY] = previous
      end
    end
  end
end
