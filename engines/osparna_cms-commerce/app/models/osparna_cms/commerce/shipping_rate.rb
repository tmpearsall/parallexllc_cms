# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # One way to ship inside a zone, with a price and the order sizes it covers.
    class ShippingRate < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      belongs_to :zone, class_name: "OsparnaCms::Commerce::ShippingZone", inverse_of: :rates

      validates :name, presence: true
      validates :amount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      validates :min_weight_oz, :max_weight_oz, numericality: { greater_than_or_equal_to: 0, allow_nil: true }
      validates :min_subtotal_cents, :max_subtotal_cents, :free_over_cents,
                numericality: { only_integer: true, greater_than_or_equal_to: 0, allow_nil: true }
      validate :limits_are_in_order

      def fits?(weight_oz:, subtotal_cents:)
        return false if min_weight_oz && weight_oz < min_weight_oz
        return false if max_weight_oz && weight_oz > max_weight_oz
        return false if min_subtotal_cents && subtotal_cents < min_subtotal_cents
        return false if max_subtotal_cents && subtotal_cents > max_subtotal_cents

        true
      end

      def price_for(subtotal_cents)
        free_over_cents && subtotal_cents >= free_over_cents ? 0 : amount_cents
      end

      private

      def limits_are_in_order
        errors.add(:max_weight_oz, "must be more than the smallest weight") if min_weight_oz && max_weight_oz && max_weight_oz < min_weight_oz
        if min_subtotal_cents && max_subtotal_cents && max_subtotal_cents < min_subtotal_cents
          errors.add(:max_subtotal_cents, "must be more than the smallest order amount")
        end
      end
    end
  end
end
