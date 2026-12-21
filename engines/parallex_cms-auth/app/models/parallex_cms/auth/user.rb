# frozen_string_literal: true

module ParallexCms
  module Auth
    class User < ApplicationRecord
      self.table_name_prefix = "parallex_cms_auth_"

      has_secure_password
      has_many :sessions, dependent: :destroy, class_name: "ParallexCms::Auth::Session"

      normalizes :email_address, with: ->(e) { e.strip.downcase }

      # Token embeds the last 10 chars of the current password_digest -- changing the
      # password changes the digest, which invalidates any reset link issued before the
      # change, without a separate token/expiry column to manage.
      generates_token_for :password_reset, expires_in: 15.minutes do
        password_digest.last(10)
      end
    end
  end
end
