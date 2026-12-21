# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Product < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      # How the shop gets the item to the buyer.
      #   stocked       the shop keeps it on the shelf and counts it
      #   supplier      the shop orders it from a supplier when it sells (the card is held until confirmed)
      #   made_to_order the shop makes it when it sells, so there is no stock to run out of
      SUPPLIES = %w[stocked supplier made_to_order].freeze

      has_many :variants, dependent: :destroy
      has_many_attached :photos

      validates :name, presence: true
      before_validation { self.category = category.to_s.squish.presence if has_attribute?(:category) }
      before_validation :clear_supplier_unless_supplied
      validates :base_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      validates :lead_days_min, :lead_days_max,
                numericality: { only_integer: true, greater_than_or_equal_to: 0, allow_nil: true },
                if: :lead_time_columns?
      validate :lead_days_in_order
      validate :supply_is_known_and_complete
      after_save { @supply_requested = nil }

      scope :active, -> { where(active: true) }

      def self.categories
        return [] unless column_names.include?("category")

        active.where.not(category: [nil, ""]).distinct.order(:category).pluck(:category)
      end

      # Ordered from a supplier when someone buys it, rather than kept on the shelf.
      def supplier_ordered?
        has_attribute?(:supplier) && made_to_order && supplier.to_s.strip != ""
      end

      # One of SUPPLIES. Worked out from the made_to_order flag and the supplier name, so shops that
      # were set up before this existed keep working with no data change.
      def supply
        return @supply_requested if @supply_requested
        return "supplier" if supplier_ordered?

        has_attribute?(:made_to_order) && made_to_order ? "made_to_order" : "stocked"
      end

      def supply=(value)
        value = value.to_s.strip
        return if value.empty?

        @supply_requested = value
        self.made_to_order = value != "stocked" if SUPPLIES.include?(value) && has_attribute?(:made_to_order)
      end

      # "Ships in 3 to 5 days", "Ready the same day". Nil when the shop does not give a lead time.
      def lead_time_text
        return unless lead_time_columns? && (lead_days_min || lead_days_max)

        low = lead_days_min || lead_days_max
        high = lead_days_max || lead_days_min
        span =
          if high.zero? then "the same day"
          elsif low == high then "in #{low} #{low == 1 ? 'day' : 'days'}"
          else "in #{low} to #{high} days"
          end
        "#{supply == 'stocked' ? 'Ships' : 'Ready'} #{span}"
      end

      # The admin form works in dollars; the table stores whole cents.
      def price_dollars
        base_price_cents && format("%.2f", base_price_cents / 100.0)
      end

      def price_dollars=(value)
        self.base_price_cents = OsparnaCms::Commerce.dollars_to_cents(value)
      end

      private

      def lead_time_columns?
        has_attribute?(:lead_days_min) && has_attribute?(:lead_days_max)
      end

      # A supplier name only means something when the item is ordered from that supplier.
      def clear_supplier_unless_supplied
        self.supplier = nil if @supply_requested && @supply_requested != "supplier" && has_attribute?(:supplier)
      end

      def lead_days_in_order
        return unless lead_time_columns? && lead_days_min && lead_days_max
        return if lead_days_max >= lead_days_min

        errors.add(:lead_days_max, "can't be less than the shortest time")
      end

      def supply_is_known_and_complete
        return unless @supply_requested

        if !SUPPLIES.include?(@supply_requested)
          errors.add(:supply, "must be stocked, supplier or made_to_order")
        elsif @supply_requested == "supplier" && supplier.to_s.strip.empty?
          errors.add(:supplier, "needs a name when you order this from a supplier")
        end
      end
    end
  end
end
