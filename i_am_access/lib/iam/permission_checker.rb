# frozen_string_literal: true

require "set"

module Iam
  # In-memory RBAC permission grid.
  #
  # The full (role -> permitted "resource:action") grid is loaded from the
  # database once at boot (see config/initializers/permission_grid.rb) and
  # memoized at the class level so that authorization checks on the request path
  # never touch the database. Call `.reload!` to rebuild after seeding or after a
  # roles/permissions change.
  class PermissionChecker
    @mutex = Mutex.new
    # role_name => Set("resource:action") for every granted permission.
    @grid = {}
    # role_name => Set("resource:action") for permissions scoped 'any_tenant'.
    @cross_tenant = {}

    class << self
      # Rebuild the grid from the database. Safe to call before migrations have
      # run — any ActiveRecord/DB error leaves an empty (fail-closed) grid.
      #
      # @return [void]
      def reload!
        @mutex.synchronize do
          grid = Hash.new { |h, k| h[k] = Set.new }
          cross = Hash.new { |h, k| h[k] = Set.new }

          Iam::Role.includes(:permissions).find_each do |role|
            role.permissions.each do |perm|
              key = "#{perm.resource}:#{perm.action}"
              grid[role.name] << key
              cross[role.name] << key if perm.scope == "any_tenant"
            end
          end

          @grid = grid
          @cross_tenant = cross
        end
        nil
      rescue ActiveRecord::ActiveRecordError, PG::Error
        # DB not ready (boot before migrate, etc). Leave grid fail-closed.
        @grid ||= {}
        @cross_tenant ||= {}
        nil
      end

      # Does any of the given roles permit (resource, action)?
      #
      # @param role_names [Array<String>]
      # @param resource [String]
      # @param action [String]
      # @return [Boolean]
      def allowed?(role_names, resource, action)
        key = "#{resource}:#{action}"
        Array(role_names).any? { |name| @grid[name]&.include?(key) }
      end

      # Does any of the given roles permit (resource, action) at 'any_tenant'
      # scope (i.e. cross-tenant access)?
      #
      # @param role_names [Array<String>]
      # @param resource [String]
      # @param action [String]
      # @return [Boolean]
      def cross_tenant?(role_names, resource, action)
        key = "#{resource}:#{action}"
        Array(role_names).any? { |name| @cross_tenant[name]&.include?(key) }
      end

      # Current grid snapshot (mainly for introspection/tests).
      # @return [Hash{String=>Set}]
      attr_reader :grid
    end
  end
end
