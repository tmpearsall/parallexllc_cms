# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Cart < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      has_many :cart_items, dependent: :destroy

      enum :status, { open: 0, converted: 1 }, default: :open

      def total_cents
        cart_items.sum { |item| item.unit_price_cents * item.quantity }
      end
    end
  end
end
