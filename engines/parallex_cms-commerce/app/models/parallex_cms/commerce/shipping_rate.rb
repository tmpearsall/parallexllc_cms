# frozen_string_literal: true

module ParallexCms
  module Commerce
    # One way to ship inside a zone, with a price and the order sizes it covers.
    class ShippingRate < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      belongs_to :zone, class_name: "ParallexCms::Commerce::ShippingZone", inverse_of: :rates

      validates :name, presence: true
      validates :amount_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      validates :min_weight_oz, :max_weight_oz, numericality: { greater_than_or_equal_to: 0, allow_nil: true }
      validates :min_subtotal_cents, :max_subtotal_cents, :free_over_cents,
                numericality: { only_integer: true, greater_than_or_equal_to: 0, allow_nil: true }
      validate :limits_are_in_order
      validate :dollars_are_amounts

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

      # Dollar boxes on the form; blank means no limit.
      %i[amount min_subtotal max_subtotal free_over].each do |name|
        define_method(:"#{name}_dollars") { (cents = self[:"#{name}_cents"]) && format("%.2f", cents / 100.0) }
        define_method(:"#{name}_dollars=") do |value|
          cents = value.to_s.strip.empty? ? nil : ParallexCms::Commerce.dollars_to_cents(value)
          # A box that is not an amount is kept as an error rather than silently dropped.
          (@bad_dollars ||= []) << name if cents.nil? && value.to_s.strip != ""
          self[:"#{name}_cents"] = name == :amount ? (cents || 0) : cents
        end
      end

      private

      def dollars_are_amounts
        Array(@bad_dollars).each { |name| errors.add(:"#{name}_cents", "must be an amount like 8 or 8.50") }
      end

      def limits_are_in_order
        errors.add(:max_weight_oz, "must be more than the smallest weight") if min_weight_oz && max_weight_oz && max_weight_oz < min_weight_oz
        if min_subtotal_cents && max_subtotal_cents && max_subtotal_cents < min_subtotal_cents
          errors.add(:max_subtotal_cents, "must be more than the smallest order amount")
        end
      end
    end
  end
end
