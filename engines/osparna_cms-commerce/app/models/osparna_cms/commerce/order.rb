# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Order < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      has_many :order_items, dependent: :destroy

      enum :status, { pending: 0, paid: 1, fulfilled: 2, cancelled: 3 }, default: :pending

      validates :customer_email, presence: true
      validates :stripe_checkout_session_id, presence: true, uniqueness: true

      # A shop that has not yet run `osparna_cms:commerce:upgrade` has no address columns.
      def shipping_address?
        has_attribute?(:shipping_line1) && shipping_line1.present?
      end

      # The address as lines for a label or an email: name, street, "City, ST 12345", country.
      def ship_to_lines
        return [] unless shipping_address?

        [
          shipping_name,
          shipping_line1,
          shipping_line2,
          [shipping_city, [shipping_state, shipping_postal_code].compact_blank.join(" ")].compact_blank.join(", "),
          shipping_country
        ].compact_blank
      end
    end
  end
end
