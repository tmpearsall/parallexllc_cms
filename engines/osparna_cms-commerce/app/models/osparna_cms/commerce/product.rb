# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Product < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      has_many :variants, dependent: :destroy
      has_many_attached :photos

      validates :name, presence: true
      before_validation { self.category = category.to_s.squish.presence if has_attribute?(:category) }
      validates :base_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

      scope :active, -> { where(active: true) }

      def self.categories
        return [] unless column_names.include?("category")

        active.where.not(category: [nil, ""]).distinct.order(:category).pluck(:category)
      end

      # Ordered from a supplier when someone buys it, rather than kept on the shelf.
      def supplier_ordered?
        has_attribute?(:supplier) && made_to_order && supplier.to_s.strip != ""
      end

      # The admin form works in dollars; the table stores whole cents.
      def price_dollars
        base_price_cents && format("%.2f", base_price_cents / 100.0)
      end

      def price_dollars=(value)
        self.base_price_cents = OsparnaCms::Commerce.dollars_to_cents(value)
      end
    end
  end
end
