# frozen_string_literal: true

module Iam
  # Thin authorization facade used by controllers. Delegates the actual decision
  # to the in-memory PermissionChecker grid and translates a denial into the
  # Iam::Errors::Forbidden exception (mapped to HTTP 403 by Iam::BaseController).
  class PolicyResolver
    class << self
      # Authorize the user to perform `action` on `resource`, or raise.
      #
      # @param user [Iam::User]
      # @param resource [String]
      # @param action [String]
      # @raise [Iam::Errors::Forbidden] when no role of the user grants the permission
      # @return [true]
      def authorize!(user, resource, action)
        unless Iam::PermissionChecker.allowed?(user.role_names, resource, action)
          raise Iam::Errors::Forbidden, "not permitted to #{action} #{resource}"
        end

        true
      end

      # Whether the user may act across tenants (scope 'any_tenant') for the
      # given resource/action.
      #
      # @param user [Iam::User]
      # @param resource [String]
      # @param action [String]
      # @return [Boolean]
      def cross_tenant_allowed?(user, resource, action)
        Iam::PermissionChecker.cross_tenant?(user.role_names, resource, action)
      end
    end
  end
end
