# frozen_string_literal: true

require "securerandom"
require "digest"

module Iam
  # Refresh tokens are stored HASHED (SHA256). The raw token is returned to the
  # client exactly once at issue time and never persisted. Tokens are single-use
  # and rotated on refresh. NOT tenant-default-scoped: workers and the refresh
  # path look these up by digest directly.
  class RefreshToken < ApplicationRecord
    TTL = 14.days

    belongs_to :user, class_name: "Iam::User"

    validates :jti, presence: true, uniqueness: true
    validates :token_digest, presence: true
    validates :expires_at, presence: true

    # Issue a new refresh token for `user`. Returns [raw_token, record].
    def self.issue(user)
      raw = SecureRandom.urlsafe_base64(48)
      record = create!(
        user: user,
        jti: SecureRandom.uuid,
        token_digest: digest(raw),
        expires_at: TTL.from_now
      )
      [raw, record]
    end

    # Find a non-revoked, non-expired token by its raw value.
    def self.find_active_by_raw(raw)
      return nil if raw.blank?

      token = find_by(token_digest: digest(raw))
      token if token&.active?
    end

    def self.digest(raw)
      Digest::SHA256.hexdigest(raw.to_s)
    end

    def active?
      revoked_at.nil? && expires_at.present? && expires_at > Time.current
    end

    def revoke!
      update!(revoked_at: Time.current) if revoked_at.nil?
    end
  end
end
