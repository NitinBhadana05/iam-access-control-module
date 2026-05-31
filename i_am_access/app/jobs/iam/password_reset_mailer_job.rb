module Iam
  # Delivers the password-reset email.
  #
  # The AuthController generates the token via
  # Iam::PasswordResetToken.issue(user) -> [raw, record] and enqueues this job
  # with the RAW token; the job only emails it. The user is loaded with
  # `unscoped` because this worker runs without a Current.tenant.
  class PasswordResetMailerJob < ApplicationJob
    queue_as :mailers

    def perform(user_id:, raw_reset_token:)
      user = Iam::User.unscoped.find(user_id)
      Iam::UserMailer.password_reset(user, raw_reset_token).deliver_now
    end
  end
end
