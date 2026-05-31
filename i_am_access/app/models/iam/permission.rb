# frozen_string_literal: true

module Iam
  class Permission < ApplicationRecord
    SAME_TENANT = "same_tenant"
    ANY_TENANT  = "any_tenant"

    SCOPES = [SAME_TENANT, ANY_TENANT].freeze

    has_many :role_permissions, class_name: "Iam::RolePermission", dependent: :destroy
    has_many :roles, through: :role_permissions, class_name: "Iam::Role"

    validates :resource, presence: true, length: { maximum: 50 }
    validates :action, presence: true, length: { maximum: 50 }
    validates :scope, presence: true, inclusion: { in: SCOPES }
    validates :resource, uniqueness: { scope: %i[action scope], case_sensitive: false }

    def cross_tenant?
      scope == ANY_TENANT
    end
  end
end
