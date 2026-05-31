# frozen_string_literal: true

require "spec_helper"

ENV["RAILS_ENV"] ||= "test"
# Stable HS256 secret for the whole suite so TokenIssuer/TokenVerifier and the
# authenticated request specs all sign/verify with the same key.
ENV["JWT_SECRET"] ||= "test-suite-hs256-secret"

require_relative "../config/environment"

abort("The Rails environment is running in production mode!") if Rails.env.production?

require "rspec/rails"
require "factory_bot_rails"
require "database_cleaner/active_record"

# Load support files (helpers, shared contexts, etc.).
Dir[Rails.root.join("spec/support/**/*.rb")].sort.each { |f| require f }

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

RSpec.configure do |config|
  config.use_transactional_fixtures = false

  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  config.include FactoryBot::Syntax::Methods
  config.include TenantHelper
  config.include ActiveJob::TestHelper

  # ---- DatabaseCleaner -----------------------------------------------------
  config.before(:suite) do
    DatabaseCleaner.allow_remote_database_url = true
    DatabaseCleaner.clean_with(:truncation)
    seed_rbac_grid!
  end

  config.before(:each) do
    DatabaseCleaner.strategy = :transaction
  end

  config.before(:each, type: :request) do
    # Request specs may rely on truncation since live-streaming controllers
    # use a separate connection and would not see transactional rows.
    DatabaseCleaner.strategy = :truncation, { except: %w[iam_roles iam_permissions iam_role_permissions] }
  end

  config.before(:each) do
    DatabaseCleaner.start
  end

  config.after(:each) do
    DatabaseCleaner.clean
    # Never let tenant context leak between examples.
    Current.tenant = nil
    Current.user = nil
    Current.request_id = nil
  end

  config.after(:each, type: :request) do
    # Rebuild the in-memory RBAC grid in case truncation wiped it.
    Iam::PermissionChecker.reload!
  end

  # Seed the RBAC roles/permissions grid (idempotent) and warm the checker.
  def seed_rbac_grid!
    load Rails.root.join("db", "seeds", "iam_permissions_setup.rb").to_s
    Iam::PermissionChecker.reload!
  end
end
