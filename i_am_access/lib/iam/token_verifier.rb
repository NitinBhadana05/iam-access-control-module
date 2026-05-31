# frozen_string_literal: true

require "jwt"

module Iam
  # Verifies and decodes HS256 access tokens. The algorithm is hard-pinned to
  # HS256 so that tokens signed with `none` or any other algorithm are rejected.
  class TokenVerifier
    ALGORITHM = "HS256"

    class << self
      # Decode and verify a JWT access token.
      #
      # @param token [String] the raw JWT
      # @return [Hash] the decoded payload (string keys)
      # @raise [Iam::Errors::ExpiredToken] when the token has expired
      # @raise [Iam::Errors::InvalidToken] for any other decode/verification failure
      def verify(token)
        raise Iam::Errors::InvalidToken, "missing token" if token.blank?

        payload, _header = JWT.decode(
          token,
          Iam::TokenIssuer.secret,
          true,
          { algorithm: ALGORITHM }
        )

        payload
      rescue JWT::ExpiredSignature
        raise Iam::Errors::ExpiredToken, "token expired"
      rescue JWT::DecodeError, JWT::VerificationError => e
        raise Iam::Errors::InvalidToken, e.message
      end
    end
  end
end
