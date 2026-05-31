# frozen_string_literal: true

module Iam
  class RolePermission < ApplicationRecord
    belongs_to :role, class_name: "Iam::Role"
    belongs_to :permission, class_name: "Iam::Permission"

    validates :role_id, uniqueness: { scope: :permission_id }
  end
end
