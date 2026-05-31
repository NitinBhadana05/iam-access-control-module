# frozen_string_literal: true

require "rails_helper"

RSpec.describe Iam::PermissionChecker do
  before do
    Iam::RbacSeed.call
    described_class.reload!
  end

  describe ".allowed?" do
    it "grants tenant_admin the ability to create users" do
      expect(described_class.allowed?(["tenant_admin"], "user", "create")).to be(true)
    end

    it "denies teacher the ability to create users" do
      expect(described_class.allowed?(["teacher"], "user", "create")).to be(false)
    end

    it "grants when ANY of the supplied roles is permitted" do
      expect(described_class.allowed?(%w[teacher tenant_admin], "user", "create")).to be(true)
    end

    it "denies an unknown role" do
      expect(described_class.allowed?(["nobody"], "user", "create")).to be(false)
    end

    it "denies for an empty role list" do
      expect(described_class.allowed?([], "user", "create")).to be(false)
    end

    it "grants teacher the ability to read absences" do
      expect(described_class.allowed?(["teacher"], "absence", "read")).to be(true)
    end
  end

  describe ".cross_tenant?" do
    it "reports platform_admin as cross-tenant for user:read (any_tenant)" do
      expect(described_class.cross_tenant?(["platform_admin"], "user", "read")).to be(true)
    end

    it "reports tenant_admin as NOT cross-tenant for user:read (same_tenant)" do
      expect(described_class.cross_tenant?(["tenant_admin"], "user", "read")).to be(false)
    end

    it "returns false for a role without the permission at all" do
      expect(described_class.cross_tenant?(["teacher"], "user", "read")).to be(false)
    end
  end

  describe ".reload!" do
    it "rebuilds the grid from the database" do
      described_class.reload!
      expect(described_class.grid).to have_key("tenant_admin")
    end
  end
end
