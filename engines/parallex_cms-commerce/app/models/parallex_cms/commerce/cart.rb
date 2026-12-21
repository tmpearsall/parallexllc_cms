# frozen_string_literal: true

module ParallexCms
  module Commerce
    class Cart < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      # A cart with an email and items, left alone this long, is shown to the owner as abandoned.
      ABANDONED_AFTER = 1.hour
      EMAIL_FORMAT = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

      has_many :cart_items, dependent: :destroy

      enum :status, { open: 0, converted: 1 }, default: :open

      # A shop installed before this feature has no email columns until it runs the upgrade.
      def self.contact_columns?
        table_exists? && column_names.include?("email")
      end

      # Unpaid carts the owner can write to: has an email, has items, idle for a while.
      def self.abandoned
        where(status: :open).where.not(email: [nil, ""])
                            .where(last_activity_at: ..ABANDONED_AFTER.ago)
                            .where(id: CartItem.select(:cart_id))
      end

      # Does anything in the cart have to be ordered from a supplier? Then the card is only held at
      # checkout, and the owner charges it once she knows the item can be had.
      def needs_hold?
        cart_items.includes(variant: :product).any? { |item| item.variant.product.supplier_ordered? }
      end

      def total_cents
        cart_items.sum { |item| item.unit_price_cents * item.quantity }
      end

      # Returns false, saving nothing, when the text is not an email address.
      def save_email(value)
        address = value.to_s.strip
        return false unless address.match?(EMAIL_FORMAT)

        update!(email: address, last_activity_at: Time.current)
        true
      end

      def record_activity
        update_column(:last_activity_at, Time.current) if self.class.column_names.include?("last_activity_at")
      end

      ADDRESS_FIELDS = %w[ship_name ship_line1 ship_line2 ship_city ship_state ship_postal_code ship_country].freeze

      # When the owner has set up shipping zones or tax, the cart asks for the address first so the
      # price is known before the buyer pays. Otherwise Stripe asks for it, as it always did.
      def self.address_mode?
        table_exists? && column_names.include?("ship_line1") && (ShippingZone.configured? || TaxRate.configured?)
      end

      # Anything that goes in a box? A cart of downloads needs no street address.
      def physical_items?
        cart_items.includes(variant: :product).any? { |item| item.variant.product.product_type_name == "physical" }
      end

      def address?
        return false unless has_attribute?(:ship_line1)
        return %w[ship_name ship_country].all? { |f| self[f].present? } unless physical_items?

        %w[ship_name ship_line1 ship_city ship_postal_code ship_country].all? { |f| self[f].present? } &&
          (ship_country != "US" || ship_state.present?)
      end

      # What Pricing and the order need to know about where this is going.
      def address_attributes
        ADDRESS_FIELDS.to_h { |field| [field.sub("ship_", "shipping_").to_sym, self[field]] }
      end

      def contacted?
        contacted_at.present?
      end
    end
  end
end
