# frozen_string_literal: true

require "jwt"
require "securerandom"

module Iam
  # Issues a signed HS256 access token plus a rotating refresh token for a user.
  class TokenIssuer
    # Access token time-to-live, in seconds (30 minutes).
    ACCESS_TTL = 1800

    # Signing algorithm. HS256 only — never accept/emit anything else.
    ALGORITHM = "HS256"

    class << self
      # Issue a fresh token pair for the given user.
      #
      # @param user [Iam::User]
      # @return [Hash] { access_token:, refresh_token:, expires_in: }
      def issue(user)
        now = Time.now.to_i

        payload = {
          sub: user.id,
          tenant_id: user.tenant_id,
          roles: user.role_names,
          jti: SecureRandom.uuid,
          iat: now,
          exp: now + ACCESS_TTL
        }

        access_token = JWT.encode(payload, secret, ALGORITHM)
        # RefreshToken.issue returns [raw_token, record]; the client only ever
        # sees the raw token (the record stores only its SHA256 digest).
        raw_refresh_token, _record = Iam::RefreshToken.issue(user)

        {
          access_token: access_token,
          refresh_token: raw_refresh_token,
          expires_in: ACCESS_TTL
        }
      end

      # HS256 signing secret. ENV takes precedence over credentials so that the
      # secret can be supplied at deploy time without re-encrypting credentials.
      #
      # @return [String]
      # @raise [RuntimeError] when no secret is configured.
      def secret
        ENV["JWT_SECRET"].presence ||
          Rails.application.credentials.dig(:jwt, :secret).presence ||
          raise("JWT secret not configured (set ENV['JWT_SECRET'] or credentials.jwt.secret)")
      end
    end
  end
end
