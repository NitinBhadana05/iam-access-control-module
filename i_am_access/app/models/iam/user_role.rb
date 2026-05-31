# frozen_string_literal: true

module Iam
  class UserRole < ApplicationRecord
    belongs_to :user, class_name: "Iam::User"
    belongs_to :role, class_name: "Iam::Role"

    validates :user_id, uniqueness: { scope: :role_id }
  end
end
