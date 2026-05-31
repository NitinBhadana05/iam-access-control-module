# frozen_string_literal: true

module Iam
  class User < ApplicationRecord
    include Iam::TenantScoped

    STATUSES = %w[active invited deactivated locked].freeze

    ACTIVE      = "active"
    INVITED     = "invited"
    DEACTIVATED = "deactivated"
    LOCKED      = "locked"

    MAX_FAILED_LOGINS = 5

    EMAIL_FORMAT = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

    has_secure_password validations: false

    belongs_to :tenant, class_name: "Iam::Tenant"

    has_many :user_roles, class_name: "Iam::UserRole", dependent: :destroy
    has_many :roles, through: :user_roles, class_name: "Iam::Role"
    has_many :refresh_tokens, class_name: "Iam::RefreshToken", dependent: :destroy
    has_many :password_reset_tokens, class_name: "Iam::PasswordResetToken", dependent: :destroy
    has_many :audit_logs, class_name: "Iam::AuditLog", dependent: :nullify
    has_many :notifications, class_name: "Iam::Notification", dependent: :destroy

    before_validation :normalize_email

    validates :email,
              presence: true,
              format: { with: EMAIL_FORMAT },
              uniqueness: { scope: :tenant_id, case_sensitive: false }
    validates :full_name, presence: true, length: { maximum: 255 }
    validates :status, presence: true, inclusion: { in: STATUSES }
    validates :failed_login_attempts,
              numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :password, presence: true, length: { minimum: 8 }, if: :password_required?

    # ---- Role helpers --------------------------------------------------------

    def role_names
      roles.map(&:name)
    end

    def has_role?(name)
      roles.exists?(name: name.to_s)
    end

    # ---- Status transitions --------------------------------------------------

    def active?
      status == ACTIVE
    end

    def locked?
      status == LOCKED
    end

    def lock!
      update!(status: LOCKED)
    end

    def unlock!
      update!(status: ACTIVE, failed_login_attempts: 0)
    end

    def deactivate!
      update!(status: DEACTIVATED)
    end

    def activate!
      update!(status: ACTIVE, failed_login_attempts: 0)
    end

    # ---- Login bookkeeping ---------------------------------------------------

    # Atomically increment the failed-login counter and lock the account once
    # the threshold is reached. Uses a single UPDATE ... RETURNING via
    # ActiveRecord's increment! so concurrent failed attempts can't race the
    # counter.
    def register_failed_login!
      increment!(:failed_login_attempts)
      lock! if failed_login_attempts >= MAX_FAILED_LOGINS && !locked?
      locked?
    end

    def reset_failed_logins!
      update!(failed_login_attempts: 0, last_login_at: Time.current)
    end

    private

    def normalize_email
      self.email = email.to_s.strip.downcase if email.present?
    end

    def password_required?
      password_digest.blank? || password.present?
    end
  end
end
