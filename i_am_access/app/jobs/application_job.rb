# Base class for all ActiveJob workers in the application.
#
# Transient failures are retried with an exponential-ish backoff
# (`:polynomially_longer`) up to 5 attempts. Once the attempts are
# exhausted the job is discarded so it lands in Sidekiq's dead set
# rather than being silently dropped or retried forever.
class ApplicationJob < ActiveJob::Base
  # Retry any unexpected error with a growing wait between attempts.
  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  # ActiveRecord deadlocks are worth retrying as well.
  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 5

  # If a record is gone by the time the job runs there is nothing to do.
  discard_on ActiveJob::DeserializationError
end
