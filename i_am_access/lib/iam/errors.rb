# frozen_string_literal: true

module Iam
  # Domain-specific error hierarchy for the IAM module. Controllers map these to
  # HTTP status codes via `rescue_from` in Iam::BaseController.
  module Errors
    # Raised by tenant-scoped models when Current.tenant is nil (fail closed).
    # Mapped to HTTP 500.
    class TenantNotSet < StandardError; end

    # Raised when a JWT cannot be decoded, fails signature/claim verification, or
    # uses a disallowed algorithm. Mapped to HTTP 401.
    class InvalidToken < StandardError; end

    # Raised when a JWT has expired (exp in the past). Mapped to HTTP 401.
    class ExpiredToken < StandardError; end

    # Raised when a request carries no valid authentication. Mapped to HTTP 401.
    class Unauthorized < StandardError; end

    # Raised when an authenticated principal lacks permission. Mapped to HTTP 403.
    class Forbidden < StandardError; end

    # Raised when an account is locked due to failed login attempts. Mapped to
    # HTTP 423.
    class AccountLocked < StandardError; end
  end
end
