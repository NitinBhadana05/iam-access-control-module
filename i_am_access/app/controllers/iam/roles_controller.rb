# frozen_string_literal: true

module Iam
  # Read-only listing of the seeded RBAC roles.
  class RolesController < BaseController
    # GET /api/v1/roles
    def index
      authorize!("role", "read")

      roles = Iam::Role.order(:name)

      render json: {
        data: roles.map { |role| serialize_role(role) }
      }, status: :ok
    end

    private

    def serialize_role(role)
      {
        id: role.id,
        name: role.name,
        description: role.description
      }
    end
  end
end
