# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class CartItem < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      belongs_to :cart
      belongs_to :variant

      validates :quantity, numericality: { only_integer: true, greater_than: 0 }
      validate :personalization_required_if_enabled
      validate :quantity_in_stock

      before_validation :snapshot_unit_price, on: :create
      after_save { cart.record_activity }
      after_destroy { cart.record_activity }

      private

      def snapshot_unit_price
        self.unit_price_cents ||= variant.effective_price_cents
      end

      def personalization_required_if_enabled
        return unless variant&.product&.personalization_enabled
        return if personalization_text.present?

        errors.add(:personalization_text, "can't be blank for this product")
      end

      def quantity_in_stock
        return unless variant && quantity

        errors.add(:quantity, "exceeds available stock") unless variant.in_stock?(quantity)
      end
    end
  end
end
