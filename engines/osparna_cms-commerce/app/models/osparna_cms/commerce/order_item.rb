# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # Snapshots product_name/variant_label/unit_price_cents at order time rather than
    # referencing Variant live -- a later price change or deleted variant must never
    # alter what a past order shows it charged.
    class OrderItem < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      belongs_to :order

      validates :product_name, :quantity, :unit_price_cents, presence: true
    end
  end
end
