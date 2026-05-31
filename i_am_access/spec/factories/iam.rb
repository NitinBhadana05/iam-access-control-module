# frozen_string_literal: true

FactoryBot.define do
  # --- Tenant ---------------------------------------------------------------
  factory :tenant, class: "Iam::Tenant" do
    sequence(:name) { |n| "#{Faker::Company.name} #{n}" }
    sequence(:slug) { |n| "tenant-#{n}-#{SecureRandom.hex(3)}" }
    status { "active" }
    timezone { "Asia/Kolkata" }

    trait :suspended do
      status { "suspended" }
    end
    trait :archived do
      status { "archived" }
    end
  end

  # --- Role -----------------------------------------------------------------
  factory :role, class: "Iam::Role" do
    sequence(:name) { |n| "role_#{n}_#{SecureRandom.hex(2)}" }
    description { Faker::Lorem.sentence }

    trait :platform_admin do
      name { "platform_admin" }
    end
    trait :tenant_admin do
      name { "tenant_admin" }
    end
    trait :scheduling_coordinator do
      name { "scheduling_coordinator" }
    end
    trait :teacher_role do
      name { "teacher" }
    end
  end

  # --- Permission -----------------------------------------------------------
  factory :permission, class: "Iam::Permission" do
    resource { "user" }
    action { "read" }
    scope { "same_tenant" }
    description { Faker::Lorem.sentence }
  end

  factory :role_permission, class: "Iam::RolePermission" do
    association :role
    association :permission
  end

  # --- User -----------------------------------------------------------------
  # Users are tenant-scoped. The factory writes tenant_id directly and saves
  # without a Current.tenant requirement by using unscoped persistence.
  factory :user, class: "Iam::User" do
    transient do
      role { nil }
    end

    association :tenant, factory: :tenant
    sequence(:email) { |n| "user#{n}_#{SecureRandom.hex(3)}@example.com" }
    full_name { Faker::Name.name }
    status { "active" }
    failed_login_attempts { 0 }
    password { "Password123!" }

    # Persist outside the tenant default-scope so creation never trips
    # TenantNotSet, regardless of the surrounding Current.tenant state.
    to_create { |instance| Iam::User.unscoped { instance.save! } }

    after(:create) do |user, evaluator|
      if evaluator.role
        role = evaluator.role.is_a?(Iam::Role) ? evaluator.role : Iam::Role.find_or_create_by!(name: evaluator.role.to_s)
        Iam::UserRole.find_or_create_by!(user_id: user.id, role_id: role.id)
        user.roles.reload
      end
    end

    trait :invited do
      status { "invited" }
    end
    trait :deactivated do
      status { "deactivated" }
    end
    trait :locked do
      status { "locked" }
    end

    trait :platform_admin do
      role { "platform_admin" }
    end
    trait :tenant_admin do
      role { "tenant_admin" }
    end
    trait :coordinator do
      role { "scheduling_coordinator" }
    end
    trait :teacher do
      role { "teacher" }
    end
  end

  # --- Refresh token --------------------------------------------------------
  factory :refresh_token, class: "Iam::RefreshToken" do
    transient do
      raw { SecureRandom.urlsafe_base64(48) }
    end
    association :user, factory: :user
    jti { SecureRandom.uuid }
    token_digest { Digest::SHA256.hexdigest(raw) }
    expires_at { 14.days.from_now }
    revoked_at { nil }
  end

  # --- Password reset token -------------------------------------------------
  factory :password_reset_token, class: "Iam::PasswordResetToken" do
    transient do
      raw { SecureRandom.urlsafe_base64(48) }
    end
    association :user, factory: :user
    token_digest { Digest::SHA256.hexdigest(raw) }
    expires_at { 1.hour.from_now }
    used_at { nil }
  end

  # --- Notification ---------------------------------------------------------
  factory :notification, class: "Iam::Notification" do
    association :tenant, factory: :tenant
    association :user, factory: :user
    kind { "account.invited" }
    title { Faker::Lorem.sentence }
    body { Faker::Lorem.paragraph }
    read_at { nil }
    to_create { |instance| Iam::Notification.unscoped { instance.save! } }
  end

  # --- Audit log ------------------------------------------------------------
  factory :audit_log, class: "Iam::AuditLog" do
    association :tenant, factory: :tenant
    association :user, factory: :user
    event_type { "login.success" }
    ip_address { Faker::Internet.ip_v4_address }
    user_agent { Faker::Internet.user_agent }
    metadata { {} }
    occurred_at { Time.current }
  end
end
