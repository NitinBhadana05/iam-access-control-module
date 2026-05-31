# frozen_string_literal: true

require "rails_helper"

# Iam::User includes Iam::TenantScoped, so it is the concrete vehicle for
# exercising the concern's behaviour.
RSpec.describe Iam::TenantScoped, type: :model do
  let(:tenant_a) { create(:tenant) }
  let(:tenant_b) { create(:tenant) }

  let!(:user_a) { with_tenant(tenant_a) { create(:user, tenant: tenant_a) } }
  let!(:user_b) { with_tenant(tenant_b) { create(:user, tenant: tenant_b) } }

  describe "fail-closed default scope" do
    it "raises TenantNotSet when Current.tenant is nil" do
      Current.tenant = nil
      expect { Iam::User.count }.to raise_error(Iam::Errors::TenantNotSet)
    end

    it "only returns rows for the current tenant" do
      with_tenant(tenant_a) do
        expect(Iam::User.pluck(:id)).to eq([user_a.id])
      end
    end

    it "returns an empty relation for a tenant with no rows of the wrong owner" do
      with_tenant(tenant_b) do
        expect(Iam::User.where(id: user_a.id)).to be_empty
      end
    end
  end

  describe ".with_tenant" do
    it "sets the tenant for the duration of the block and restores it on return" do
      Current.tenant = tenant_a
      result = Iam::User.with_tenant(tenant_b) do
        expect(Current.tenant).to eq(tenant_b)
        :done
      end
      expect(result).to eq(:done)
      expect(Current.tenant).to eq(tenant_a)
    end

    it "restores the previous tenant even when the block raises" do
      Current.tenant = tenant_a
      expect do
        Iam::User.with_tenant(tenant_b) { raise "boom" }
      end.to raise_error("boom")
      expect(Current.tenant).to eq(tenant_a)
    end

    it "restores nil when there was no prior tenant" do
      Current.tenant = nil
      Iam::User.with_tenant(tenant_a) { :noop }
      expect(Current.tenant).to be_nil
    end
  end

  describe ".unscoped_for_system" do
    it "bypasses the tenant filter inside the block" do
      Current.tenant = nil
      ids = Iam::User.unscoped_for_system { Iam::User.pluck(:id) }
      expect(ids).to include(user_a.id, user_b.id)
    end

    it "restores the bypass flag on exit" do
      Current.tenant = nil
      Iam::User.unscoped_for_system { :noop }
      expect { Iam::User.count }.to raise_error(Iam::Errors::TenantNotSet)
    end

    it "restores the bypass flag even on exception" do
      Current.tenant = nil
      expect do
        Iam::User.unscoped_for_system { raise "boom" }
      end.to raise_error("boom")
      expect { Iam::User.count }.to raise_error(Iam::Errors::TenantNotSet)
    end
  end
end
