# frozen_string_literal: true

require "uri"

module OsparnaCms
  module Commerce
    # The few things the shop owner may change without a developer. There is one row.
    class ShopSetting < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      before_validation do
        self.owner_email = owner_email.to_s.strip.presence
        # One line, so it can never break an email subject.
        self.shop_name = shop_name.to_s.squish.presence
      end

      validates :shop_name, length: { maximum: 80 }, allow_nil: true

      validates :owner_email, length: { maximum: 200 },
                              format: { with: URI::MailTo::EMAIL_REGEXP, message: "does not look like an email address" },
                              allow_nil: true

      # The row to show and save. Not saved until the owner saves it.
      def self.current
        order(:id).first || new
      end

      # The shop's name as the owner wants it in email subjects. Same rule as owner_email: what the owner
      # saved wins (blank means no name), and before that SHOP_NAME may name it.
      def self.shop_name
        return nil unless table_exists?

        row = order(:id).first
        row ? row.shop_name.presence : ENV["SHOP_NAME"].presence
      end

      # Where owner emails go. Once the owner has saved the setting, what they saved wins, and a blank
      # means "send me nothing". Before that, a shop can name an address in SHOP_OWNER_EMAIL.
      def self.owner_email
        return nil unless table_exists?

        row = order(:id).first
        row ? row.owner_email.presence : ENV["SHOP_OWNER_EMAIL"].presence
      end
    end
  end
end
