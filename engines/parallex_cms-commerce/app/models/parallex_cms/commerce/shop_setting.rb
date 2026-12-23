# frozen_string_literal: true

require "uri"

module ParallexCms
  module Commerce
    # The few things the shop owner may change without a developer. There is one row.
    class ShopSetting < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      before_validation do
        self.owner_email = owner_email.to_s.strip.presence
        # One line, so it can never break an email subject.
        self.shop_name = shop_name.to_s.squish.presence
      end

      before_validation do
        self.shop_phone = shop_phone.to_s.squish.presence if has_attribute?(:shop_phone)
        self.receipt_note = receipt_note.to_s.squish.presence if has_attribute?(:receipt_note)
        self.shop_address = shop_address.to_s.strip.presence if has_attribute?(:shop_address)
      end

      DEFAULT_MATERIAL_LABEL = "Material"
      DEFAULT_MAX_COLORS = 8
      MAX_COLORS_LIMIT = 50

      before_validation do
        self.material_label = material_label.to_s.squish.presence if has_attribute?(:material_label)
      end

      DEFAULT_QUOTE_PROMPT = "Need something not listed?"
      DEFAULT_VARIANT_LABEL = "Option"
      LEAD_TIME_UNITS = %w[days weeks].freeze

      before_validation do
        self.quote_prompt = quote_prompt.to_s.squish.presence if has_attribute?(:quote_prompt)
        self.variant_label = variant_label.to_s.squish.presence || DEFAULT_VARIANT_LABEL if has_attribute?(:variant_label)
      end

      validates :quote_prompt, length: { maximum: 120 }, if: -> { has_attribute?(:quote_prompt) }
      validates :variant_label, length: { maximum: 30 }, if: -> { has_attribute?(:variant_label) }
      validates :lead_time_unit, inclusion: { in: LEAD_TIME_UNITS }, if: -> { has_attribute?(:lead_time_unit) }

      validates :shop_name, length: { maximum: 80 }, allow_nil: true
      validates :material_label, length: { maximum: 30 }, allow_nil: true, if: -> { has_attribute?(:material_label) }
      validates :quote_max_colors, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_COLORS_LIMIT },
                                   if: -> { has_attribute?(:quote_max_colors) }

      validates :owner_email, length: { maximum: 200 },
                              format: { with: URI::MailTo::EMAIL_REGEXP, message: "does not look like an email address" },
                              allow_nil: true

      # Lines for the top of a receipt, from what the owner saved in settings.
      def self.receipt_header
        row = table_exists? ? order(:id).first : nil
        lines = [shop_name, (row.shop_address.to_s.lines.map(&:strip) if row&.has_attribute?(:shop_address)),
                 (row.shop_phone if row&.has_attribute?(:shop_phone))]
        lines.flatten.compact_blank
      end

      def self.receipt_note
        row = table_exists? ? order(:id).first : nil
        row.receipt_note if row&.has_attribute?(:receipt_note)
      end

      # What the first choice on a product is called to the buyer: "Material" by default, or "Maker", "Supplier"...
      def self.material_label
        row = table_exists? ? order(:id).first : nil
        (row.material_label.presence if row&.has_attribute?(:material_label)) || DEFAULT_MATERIAL_LABEL
      end

      # Whether a quote request must come with a phone number. Yes unless the owner turned it off.
      def self.quote_phone_required?
        row = table_exists? ? order(:id).first : nil
        row&.has_attribute?(:quote_phone_required) ? row.quote_phone_required : true
      end

      # The most colors a quote request may ask for.
      def self.quote_max_colors
        row = table_exists? ? order(:id).first : nil
        (row.quote_max_colors if row&.has_attribute?(:quote_max_colors)) || DEFAULT_MAX_COLORS
      end

      # The line that offers a quote on a product page. Blank (saved empty) means the shop shows no such line.
      def self.quote_prompt
        row = table_exists? ? order(:id).first : nil
        return DEFAULT_QUOTE_PROMPT unless row&.has_attribute?(:quote_prompt)

        row.quote_prompt
      end

      # What the dropdown of a product's options is called ("Option", "Length", "Size"...).
      def self.variant_label
        row = table_exists? ? order(:id).first : nil
        (row.variant_label.presence if row&.has_attribute?(:variant_label)) || DEFAULT_VARIANT_LABEL
      end

      # "days" or "weeks": how lead times read to a buyer.
      def self.lead_time_unit
        row = table_exists? ? order(:id).first : nil
        (row.lead_time_unit if row&.has_attribute?(:lead_time_unit)).presence || "days"
      end

      # Has the owner said how shipping is charged? Yes once there is a shipping zone, or once they have said "we ship
      # free". A shop from before this switch existed (no column) is treated as decided, so nothing changes for it.
      def self.shipping_decided?
        return true unless table_exists? && column_names.include?("free_shipping_ok")

        ShippingZone.configured? || order(:id).first&.free_shipping_ok? || false
      end

      # True when the shop has something to ship but no way to charge for it: the owner needs to set shipping up.
      def self.shipping_unset?
        return false if shipping_decided?
        return false unless Product.table_exists?

        Product.where(product_type: "physical", active: true).exists?
      end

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
