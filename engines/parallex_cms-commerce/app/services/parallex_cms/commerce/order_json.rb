# frozen_string_literal: true

module ParallexCms
  module Commerce
    # An order as the JSON API shows it. Money is in cents. Weight is in ounces and size in inches;
    # both are null when the lines of the order do not agree or have no data.
    module OrderJson
      def self.call(order)
        {
          id: order.id,
          status: order.status,
          placed_at: order.created_at.iso8601,
          paid_at: (order.paid_at&.iso8601 if order.has_attribute?(:paid_at)),
          customer: { name: order.customer_name, email: order.customer_email,
                      phone: (order.customer_phone if order.has_attribute?(:customer_phone)) },
          ship_to: ship_to(order),
          package: { weight_oz: PirateShipExport.weight_for(order)&.to_f,
                     length_in: dims(order)[0], width_in: dims(order)[1], height_in: dims(order)[2] },
          items: order.order_items.map { |item| item_json(item) },
          totals: { subtotal_cents: order.try(:subtotal_cents), shipping_cents: order.try(:shipping_cents),
                    tax_cents: order.try(:tax_cents), discount_cents: order.try(:discount_cents),
                    total_cents: order.total_cents, refunded_cents: order.try(:refunded_cents) },
          shipping_method: order.try(:shipping_method),
          shipped_at: (order.shipped_at&.iso8601 if order.has_attribute?(:shipped_at)),
          tracking: { number: order.try(:tracking_number), carrier: order.try(:tracking_carrier) }
        }
      end

      def self.ship_to(order)
        return nil unless order.shipping_address?

        { name: order.shipping_name.presence || order.customer_name, line1: order.shipping_line1,
          line2: order.shipping_line2, city: order.shipping_city, state: order.shipping_state,
          postal_code: order.shipping_postal_code, country: order.shipping_country }
      end

      def self.dims(order)
        PirateShipExport.dimensions_for(order).map { |d| d&.to_f }
      end

      def self.item_json(item)
        { name: item.product_name, variant: item.variant_label, quantity: item.quantity,
          unit_price_cents: item.unit_price_cents, weight_oz: item.try(:weight_oz)&.to_f }
      end
    end
  end
end
