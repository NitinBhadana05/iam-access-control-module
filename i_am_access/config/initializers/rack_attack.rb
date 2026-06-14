# frozen_string_literal: true

# Brute-force / abuse protection for the public authentication endpoints.
#
# Throttle counters are stored in Rails.cache (Redis in production). In the test
# environment the cache is a null_store, so these throttles are inert and never
# interfere with deterministic specs.
#
# Per-account lockout still lives in Iam::AuthController (5 failed passwords ->
# 423); these IP/credential throttles are an additional, transport-level guard.
class Rack::Attack
  LOGIN_PATH = "/api/v1/auth/login"
  RESET_PATH = "/api/v1/auth/password_reset"

  ### Throttle login attempts by IP address.
  throttle("login/ip", limit: 10, period: 60) do |req|
    req.ip if req.post? && req.path == LOGIN_PATH
  end

  ### Throttle login attempts by submitted email (slows targeted credential stuffing).
  throttle("login/email", limit: 5, period: 20 * 60) do |req|
    if req.post? && req.path == LOGIN_PATH
      email = req.params["email"].to_s.downcase.strip
      email.presence
    end
  end

  ### Throttle password-reset requests by IP.
  throttle("password_reset/ip", limit: 5, period: 60 * 60) do |req|
    req.ip if req.post? && req.path == RESET_PATH
  end

  ### Uniform JSON 429 response with a Retry-After hint.
  self.throttled_responder = lambda do |request|
    match_data = request.env["rack.attack.match_data"] || {}
    retry_after = (match_data[:period] || 60).to_i

    [
      429,
      { "Content-Type" => "application/json", "Retry-After" => retry_after.to_s },
      [{ error: "too_many_requests" }.to_json]
    ]
  end
end

# Insert the middleware (skip in test so throttles never affect the suite).
Rails.application.config.middleware.use Rack::Attack unless Rails.env.test?
