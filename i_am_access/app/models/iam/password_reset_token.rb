# frozen_string_literal: true

require "securerandom"
require "digest"

module Iam
  # Password reset tokens are stored HASHED (SHA256), single-use, 1-hour TTL.
  # NOT tenant-default-scoped: the reset-confirm path looks them up by digest.
  class PasswordResetToken < ApplicationRecord
    TTL = 1.hour

    belongs_to :user, class_name: "Iam::User"

    validates :token_digest, presence: true
    validates :expires_at, presence: true

    # Issue a new reset token for `user`. Returns [raw_token, record].
    def self.issue(user)
      raw = SecureRandom.urlsafe_base64(48)
      record = create!(
        user: user,
        token_digest: digest(raw),
        expires_at: TTL.from_now
      )
      [raw, record]
    end

    def self.find_active_by_raw(raw)
      return nil if raw.blank?

      token = find_by(token_digest: digest(raw))
      token if token&.active?
    end

    def self.digest(raw)
      Digest::SHA256.hexdigest(raw.to_s)
    end

    def active?
      used_at.nil? && expires_at.present? && expires_at > Time.current
    end

    def mark_used!
      update!(used_at: Time.current)
    end
  end
end
