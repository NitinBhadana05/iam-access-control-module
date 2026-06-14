# frozen_string_literal: true

module Iam
  # Self-service profile for the authenticated user. Any authenticated user may
  # read and update their OWN profile without an RBAC permission (the resource is
  # implicitly Current.user). Only safe, self-editable fields are exposed;
  # email, status and role changes remain admin-only via UsersController.
  class ProfileController < BaseController
    # GET /api/v1/me
    def show
      render json: Iam::UserSerializer.call(current_user.tap { |u| u.roles.reload }), status: :ok
    end

    # PATCH /api/v1/me
    def update
      changes = {}
      changes[:full_name] = profile_params[:full_name] if profile_params.key?(:full_name)

      Iam::User.with_tenant(Current.tenant) do
        current_user.update!(changes) if changes.any?
      end

      audit!("profile.updated", fields: changes.keys.map(&:to_s)) if changes.any?

      render json: Iam::UserSerializer.call(current_user.tap { |u| u.roles.reload }), status: :ok
    end

    private

    def profile_params
      params.permit(:full_name)
    end
  end
end
