# frozen_string_literal: true

require "rails_helper"

RSpec.describe Iam::User, type: :model do
  let(:tenant) { create(:tenant) }

  around do |example|
    with_tenant(tenant) { example.run }
  end

  describe "validations" do
    it "is valid with the factory defaults" do
      expect(build(:user, tenant: tenant)).to be_valid
    end

    it "requires an email" do
      user = build(:user, tenant: tenant, email: nil)
      expect(user).not_to be_valid
      expect(user.errors[:email]).to be_present
    end

    it "rejects a malformed email" do
      user = build(:user, tenant: tenant, email: "not-an-email")
      expect(user).not_to be_valid
      expect(user.errors[:email]).to be_present
    end

    it "requires a full_name" do
      user = build(:user, tenant: tenant, full_name: nil)
      expect(user).not_to be_valid
      expect(user.errors[:full_name]).to be_present
    end

    it "rejects an unknown status" do
      user = build(:user, tenant: tenant, status: "banana")
      expect(user).not_to be_valid
      expect(user.errors[:status]).to be_present
    end

    it "rejects a negative failed_login_attempts" do
      user = build(:user, tenant: tenant, failed_login_attempts: -1)
      expect(user).not_to be_valid
    end

    it "normalizes email to lowercase/stripped before validation" do
      user = create(:user, tenant: tenant, email: "  MixedCase@Example.COM ")
      expect(user.email).to eq("mixedcase@example.com")
    end
  end

  describe "tenant-scoped email uniqueness" do
    it "rejects a duplicate email within the same tenant (case-insensitive)" do
      create(:user, tenant: tenant, email: "dup@example.com")
      dup = build(:user, tenant: tenant, email: "DUP@example.com")
      expect(dup).not_to be_valid
      expect(dup.errors[:email]).to be_present
    end

    it "allows the same email in a different tenant" do
      create(:user, tenant: tenant, email: "shared@example.com")
      other_tenant = create(:tenant)
      with_tenant(other_tenant) do
        other = build(:user, tenant: other_tenant, email: "shared@example.com")
        expect(other).to be_valid
      end
    end
  end

  describe "password" do
    it "authenticates with the correct password" do
      user = create(:user, tenant: tenant, password: "Password123!")
      expect(user.authenticate("Password123!")).to be_truthy
    end

    it "rejects an incorrect password" do
      user = create(:user, tenant: tenant, password: "Password123!")
      expect(user.authenticate("wrong")).to be_falsey
    end
  end

  describe "#register_failed_login!" do
    it "atomically increments the failed-login counter" do
      user = create(:user, tenant: tenant, failed_login_attempts: 0)
      user.register_failed_login!
      expect(user.reload.failed_login_attempts).to eq(1)
    end

    it "locks the account on the 5th consecutive failure" do
      user = create(:user, tenant: tenant, failed_login_attempts: 0, status: "active")

      4.times { user.register_failed_login! }
      expect(user.reload).not_to be_locked
      expect(user.failed_login_attempts).to eq(4)

      locked = user.register_failed_login!
      expect(locked).to be(true)
      expect(user.reload).to be_locked
      expect(user.failed_login_attempts).to eq(5)
    end

    it "increments atomically even across reloaded instances" do
      user = create(:user, tenant: tenant, failed_login_attempts: 0)
      same = Iam::User.find(user.id)

      user.register_failed_login!
      same.register_failed_login!

      expect(Iam::User.find(user.id).failed_login_attempts).to eq(2)
    end
  end

  describe "#reset_failed_logins!" do
    it "zeroes the counter and stamps last_login_at" do
      user = create(:user, tenant: tenant, failed_login_attempts: 3, last_login_at: nil)
      freeze = Time.current
      allow(Time).to receive(:current).and_return(freeze)

      user.reset_failed_logins!

      expect(user.reload.failed_login_attempts).to eq(0)
      expect(user.last_login_at).to be_within(1.second).of(freeze)
    end
  end

  describe "status helpers" do
    it "#deactivate! sets status to deactivated" do
      user = create(:user, tenant: tenant, status: "active")
      user.deactivate!
      expect(user.reload.status).to eq("deactivated")
    end

    it "#unlock! reactivates and resets the counter" do
      user = create(:user, tenant: tenant, status: "locked", failed_login_attempts: 5)
      user.unlock!
      expect(user.reload).to be_active
      expect(user.failed_login_attempts).to eq(0)
    end
  end

  describe "#role_names" do
    it "returns the assigned role names" do
      user = create(:user, tenant: tenant, role: "teacher")
      expect(user.role_names).to include("teacher")
    end
  end
end
