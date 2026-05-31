# frozen_string_literal: true

module Iam
  # Plain serializer for Iam::User. Exposes only the public-facing fields.
  #
  #   Iam::UserSerializer.call(user)          #=> { id:, email:, ... }
  #   Iam::UserSerializer.collection(users)   #=> [ {...}, {...} ]
  module UserSerializer
    module_function

    # @param user [Iam::User]
    # @return [Hash]
    def call(user)
      return nil if user.nil?

      {
        id: user.id,
        email: user.email,
        full_name: user.full_name,
        role: primary_role_name(user),
        status: user.status,
        last_login_at: user.last_login_at&.iso8601
      }
    end

    def collection(users)
      users.map { |u| call(u) }
    end

    # The data model allows multiple roles; the API surface presents a single
    # "primary" role (the first assigned) for simplicity. Falls back to nil.
    def primary_role_name(user)
      if user.respond_to?(:roles) && user.association(:roles).loaded?
        user.roles.first&.name
      elsif user.respond_to?(:roles)
        user.roles.first&.name
      end
    end
  end
end
