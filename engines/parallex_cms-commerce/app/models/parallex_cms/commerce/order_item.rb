# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Snapshots product_name/variant_label/unit_price_cents at order time rather than
    # referencing Variant live -- a later price change or deleted variant must never
    # alter what a past order shows it charged.
    class OrderItem < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      # Hand-set by the owner as she orders from the supplier. The order is how a line moves along.
      SUPPLIER_STATUSES = {
        "needs_ordering" => "Needs ordering", "ordered" => "Ordered", "confirmed" => "Supplier confirmed",
        "supplier_out" => "Supplier is out", "shipped" => "Supplier shipped"
      }.freeze

      belongs_to :order

      include PersonalizationSummary

      validates :supplier_status, inclusion: { in: SUPPLIER_STATUSES.keys }, allow_nil: true, if: -> { has_attribute?(:supplier_status) }

      def self.supplier_columns?
        column_names.include?("supplier_status")
      end

      def supplier_out?
        has_attribute?(:supplier_status) && supplier_status == "supplier_out"
      end

      def line_total_cents
        unit_price_cents * quantity
      end

      validates :product_name, :quantity, :unit_price_cents, presence: true
    end
  end
end
