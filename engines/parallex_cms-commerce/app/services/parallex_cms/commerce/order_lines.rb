# frozen_string_literal: true

module ParallexCms
  module Commerce
    # How a cart line becomes an order line, and how stock is taken, shared by web orders (paid on Stripe)
    # and orders the owner takes by phone.
    module OrderLines
      # What the order line records. Supplier fields are skipped on a shop that has not run the upgrade,
      # because the customer has already paid and the order must still save.
      def self.attributes_for(item)
        product = item.variant.product
        attributes = {
          product_name: product.name,
          variant_label: item.variant.label,
          personalization_text: item.personalization_text,
          personalization_choices: item.personalization_answers,
          quantity: item.quantity,
          unit_price_cents: item.unit_price_cents,
          product_id: product.id,
          weight_oz: product.shipping_weight_oz,
          return_summary: product.return_summary
        }.merge(product.shipping_dimensions)
        if product.supplier_ordered?
          attributes[:supplier] = product.supplier
          attributes[:supplier_status] = "needs_ordering"
        end
        attributes.slice(*OrderItem.column_names.map(&:to_sym))
      end

      def self.take_from_stock(item)
        item.variant.decrement!(:stock_quantity, item.quantity) unless item.variant.product.made_to_order
      end
    end
  end
end
