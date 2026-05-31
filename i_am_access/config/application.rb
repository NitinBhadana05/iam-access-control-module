require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module SubstituteScheduling
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # API-only application: no view middleware, cookies, or sessions by default.
    config.api_only = true

    # ---------------------------------------------------------------------------
    # Autoloading / eager loading of the lib/iam module.
    # All IAM module library code (TokenIssuer, TokenVerifier, PermissionChecker,
    # Errors, etc.) lives under lib/iam and must be autoloaded + eager loaded.
    # ---------------------------------------------------------------------------
    config.autoload_paths << Rails.root.join("lib")
    config.eager_load_paths << Rails.root.join("lib")

    # ---------------------------------------------------------------------------
    # Background jobs run through Sidekiq.
    # ---------------------------------------------------------------------------
    config.active_job.queue_adapter = :sidekiq

    # ---------------------------------------------------------------------------
    # Multi-tenancy request context. The `Current` CurrentAttributes class
    # (app/models/current.rb) is reset between requests automatically by Rails.
    # We also reset it around ActiveJob execution so workers never leak tenant
    # context across jobs.
    # ---------------------------------------------------------------------------
    config.active_job.queue_name_prefix = nil

    # Default time zone for the platform (per-tenant overrides handled in app).
    config.time_zone = "Asia/Kolkata"

    # Generators: use RSpec + FactoryBot.
    config.generators do |g|
      g.test_framework :rspec, fixtures: true, view_specs: false, helper_specs: false, routing_specs: false
      g.fixture_replacement :factory_bot, dir: "spec/factories"
    end
  end
end
