# frozen_string_literal: true

require "rails_helper"
require "jwt"

RSpec.describe Iam::TokenVerifier do
  let(:secret) { "test-secret-please-ignore" }

  around do |example|
    original = ENV["JWT_SECRET"]
    ENV["JWT_SECRET"] = secret
    example.run
  ensure
    ENV["JWT_SECRET"] = original
  end

  def base_payload(overrides = {})
    now = Time.now.to_i
    {
      "sub" => 1,
      "tenant_id" => 1,
      "roles" => ["teacher"],
      "jti" => SecureRandom.uuid,
      "iat" => now,
      "exp" => now + 1800
    }.merge(overrides)
  end

  describe ".verify" do
    it "decodes a validly signed HS256 token" do
      token = JWT.encode(base_payload, secret, "HS256")
      payload = described_class.verify(token)
      expect(payload["sub"]).to eq(1)
      expect(payload["roles"]).to eq(["teacher"])
    end

    it "raises InvalidToken for a blank token" do
      expect { described_class.verify("") }.to raise_error(Iam::Errors::InvalidToken)
      expect { described_class.verify(nil) }.to raise_error(Iam::Errors::InvalidToken)
    end

    it "raises InvalidToken for a token signed with the wrong secret (tampered)" do
      token = JWT.encode(base_payload, "different-secret", "HS256")
      expect { described_class.verify(token) }.to raise_error(Iam::Errors::InvalidToken)
    end

    it "raises InvalidToken for a structurally tampered token" do
      token = JWT.encode(base_payload, secret, "HS256")
      tampered = token[0...-3] + "abc"
      expect { described_class.verify(tampered) }.to raise_error(Iam::Errors::InvalidToken)
    end

    it "rejects an alg 'none' token built manually" do
      header  = Base64.urlsafe_encode64({ alg: "none", typ: "JWT" }.to_json, padding: false)
      body    = Base64.urlsafe_encode64(base_payload.to_json, padding: false)
      none_token = "#{header}.#{body}." # empty signature

      expect { described_class.verify(none_token) }.to raise_error(Iam::Errors::InvalidToken)
    end

    it "rejects a token signed with an unexpected algorithm (HS512)" do
      token = JWT.encode(base_payload, secret, "HS512")
      expect { described_class.verify(token) }.to raise_error(Iam::Errors::InvalidToken)
    end

    it "raises ExpiredToken for an expired token" do
      expired = base_payload("iat" => Time.now.to_i - 3600, "exp" => Time.now.to_i - 60)
      token = JWT.encode(expired, secret, "HS256")
      expect { described_class.verify(token) }.to raise_error(Iam::Errors::ExpiredToken)
    end
  end
end
