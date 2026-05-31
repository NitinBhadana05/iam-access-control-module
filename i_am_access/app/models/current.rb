# frozen_string_literal: true

# Per-request / per-job execution context. Rails resets this automatically
# between web requests; we also reset it around ActiveJob execution so that
# tenant context never leaks across jobs.
class Current < ActiveSupport::CurrentAttributes
  attribute :tenant, :user, :request_id
end
