# frozen_string_literal: true

module Iam
  class Notification < ApplicationRecord
    include Iam::TenantScoped

    belongs_to :tenant, class_name: "Iam::Tenant"
    belongs_to :user, class_name: "Iam::User"

    validates :kind, presence: true, length: { maximum: 60 }
    validates :title, length: { maximum: 255 }

    scope :unread, -> { where(read_at: nil) }
    scope :read, -> { where.not(read_at: nil) }

    def read?
      read_at.present?
    end

    def mark_read!
      update!(read_at: Time.current) if read_at.nil?
    end
  end
end
