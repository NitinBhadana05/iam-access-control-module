# frozen_string_literal: true

module Iam
  class Tenant < ApplicationRecord
    STATUSES = %w[active suspended archived].freeze

    ACTIVE    = "active"
    SUSPENDED = "suspended"
    ARCHIVED  = "archived"

    has_many :users, class_name: "Iam::User", dependent: :destroy
    has_many :audit_logs, class_name: "Iam::AuditLog", dependent: :destroy
    has_many :notifications, class_name: "Iam::Notification", dependent: :destroy

    validates :name, presence: true, length: { maximum: 255 }
    validates :slug,
              presence: true,
              uniqueness: { case_sensitive: false },
              length: { maximum: 60 },
              format: { with: /\A[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\z/, message: "must be lowercase alphanumeric with hyphens" }
    validates :status, presence: true, inclusion: { in: STATUSES }
    validates :timezone, presence: true, length: { maximum: 60 }

    scope :active, -> { where(status: ACTIVE) }

    def active?
      status == ACTIVE
    end
  end
end
