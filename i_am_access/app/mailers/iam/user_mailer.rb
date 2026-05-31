module Iam
  # Transactional emails sent to users for account lifecycle events.
  #
  # Both actions receive the RAW (un-hashed) token. The persisted
  # Iam::PasswordResetToken stores only the SHA256 digest, so the raw value is
  # only ever known at issue time and must be carried through to the email.
  #
  # The set-password / reset link is built against ENV['APP_URL']
  # (default http://localhost:3000) so the same template works for both the
  # invitation set-password flow and the password-reset flow.
  class UserMailer < ApplicationMailer
    # Sent when an admin invites a new user. The token doubles as the
    # initial set-password token (we reuse Iam::PasswordResetToken for the
    # invite flow).
    def invitation(user, token)
      @user = user
      @token = token
      @app_url = app_url

      mail(
        to: user.email,
        subject: "You've been invited to Substitute Scheduling"
      )
    end

    # Sent when a user requests a password reset.
    def password_reset(user, token)
      @user = user
      @token = token
      @app_url = app_url

      mail(
        to: user.email,
        subject: "Reset your Substitute Scheduling password"
      )
    end

    private

    def app_url
      ENV.fetch("APP_URL", "http://localhost:3000")
    end
  end
end
