module Iam
  # Delivers the invitation / account-activation email for a newly invited user.
  #
  # The controller generates the set-password token via
  # Iam::PasswordResetToken.issue(user) and enqueues this job with the RAW
  # token (the persisted record only stores its SHA256 digest). This job simply
  # emails that raw token to the user so they can set their initial password.
  #
  # The user is loaded with `unscoped` because invited users may be created
  # outside of a request's tenant context and this worker has no Current.tenant.
  class AccountActivationMailerJob < ApplicationJob
    queue_as :mailers

    def perform(user_id:, raw_invite_token:)
      user = Iam::User.unscoped.find(user_id)
      Iam::UserMailer.invitation(user, raw_invite_token).deliver_now
    end
  end
end
