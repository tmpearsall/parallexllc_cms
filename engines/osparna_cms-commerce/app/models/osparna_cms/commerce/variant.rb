# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # One buyable combination of a product's options -- a wig's color+length, a print's
    # color, or (for a product with no variants at all) nothing. Not every axis applies
    # to every product, so both color and length_inches are nullable rather than forcing
    # every product into the same two-axis shape.
    class Variant < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      belongs_to :product

      validates :stock_quantity, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

      # Blank means "use the product's price".
      def price_dollars
        price_cents && format("%.2f", price_cents / 100.0)
      end

      def price_dollars=(value)
        self.price_cents = value.to_s.strip.empty? ? nil : OsparnaCms::Commerce.dollars_to_cents(value)
      end

      def effective_price_cents
        price_cents || product.base_price_cents
      end

      def label
        [color, length_inches.present? ? "#{length_inches} in" : nil].compact.join(" / ").presence
      end

      def in_stock?(quantity = 1)
        return true if product&.made_to_order

        stock_quantity >= quantity
      end
    end
  end
end
