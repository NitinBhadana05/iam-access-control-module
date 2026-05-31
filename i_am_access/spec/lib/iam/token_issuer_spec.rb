# frozen_string_literal: true

require "rails_helper"
require "jwt"

RSpec.describe Iam::TokenIssuer do
  let(:tenant) { create(:tenant) }
  let(:user) { with_tenant(tenant) { create(:user, tenant: tenant, role: "teacher") } }

  around do |example|
    original = ENV["JWT_SECRET"]
    ENV["JWT_SECRET"] = "test-secret-please-ignore"
    example.run
  ensure
    ENV["JWT_SECRET"] = original
  end

  describe ".issue" do
    it "returns an access token, refresh token and expiry" do
      result = described_class.issue(user)
      expect(result).to include(:access_token, :refresh_token, :expires_in)
      expect(result[:access_token]).to be_a(String)
      expect(result[:refresh_token]).to be_a(String)
    end

    it "sets the access token TTL to 30 minutes (1800s)" do
      result = described_class.issue(user)
      expect(result[:expires_in]).to eq(1800)
    end

    it "encodes the expected claims (sub, tenant_id, roles, jti, iat, exp)" do
      token = described_class.issue(user)[:access_token]
      payload, header = JWT.decode(token, ENV["JWT_SECRET"], true, { algorithm: "HS256" })

      expect(header["alg"]).to eq("HS256")
      expect(payload["sub"]).to eq(user.id)
      expect(payload["tenant_id"]).to eq(user.tenant_id)
      expect(payload["roles"]).to include("teacher")
      expect(payload["jti"]).to be_present
      expect(payload["exp"] - payload["iat"]).to eq(1800)
    end

    it "persists a hashed (not raw) refresh token" do
      result = described_class.issue(user)
      raw = result[:refresh_token]
      digest = Digest::SHA256.hexdigest(raw)

      record = Iam::RefreshToken.unscoped { Iam::RefreshToken.find_by(token_digest: digest) }
      expect(record).to be_present
      expect(Iam::RefreshToken.unscoped { Iam::RefreshToken.find_by(token_digest: raw) }).to be_nil
    end
  end
end
