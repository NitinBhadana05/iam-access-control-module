# frozen_string_literal: true

module Iam
  class Role < ApplicationRecord
    PLATFORM_ADMIN        = "platform_admin"
    TENANT_ADMIN          = "tenant_admin"
    SCHEDULING_COORDINATOR = "scheduling_coordinator"
    TEACHER               = "teacher"

    NAMES = [PLATFORM_ADMIN, TENANT_ADMIN, SCHEDULING_COORDINATOR, TEACHER].freeze

    has_many :role_permissions, class_name: "Iam::RolePermission", dependent: :destroy
    has_many :permissions, through: :role_permissions, class_name: "Iam::Permission"
    has_many :user_roles, class_name: "Iam::UserRole", dependent: :destroy
    has_many :users, through: :user_roles, class_name: "Iam::User"

    validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 50 }
  end
end
