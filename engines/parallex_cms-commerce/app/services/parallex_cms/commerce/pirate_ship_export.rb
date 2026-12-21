# frozen_string_literal: true

require "csv"

module ParallexCms
  module Commerce
    # A spreadsheet of the orders that are ready to ship, for Pirate Ship's "import spreadsheet".
    # Pirate Ship lets you match columns by name the first time and remembers the match, so the
    # headers here are plain words. Weight is in ounces, size in inches.
    class PirateShipExport
      HEADERS = ["Order ID", "Name", "Email", "Phone", "Address Line 1", "Address Line 2", "City", "State", "ZIP",
                 "Country", "Weight (oz)", "Length (in)", "Width (in)", "Height (in)", "Contents", "Order total"].freeze

      # Paid or in production, with an address, not yet shipped. Orders for downloads have no address and are left out.
      def self.orders
        Order.where(status: %i[paid in_production]).includes(:order_items).order(:id).select(&:shipping_address?)
      end

      # Total weight in ounces (a string, "%g"), or nil when any line has no weight.
      def self.weight_for(order)
        new([]).send(:weight, order)
      end

      # [length, width, height] as strings, or three nils when the lines disagree or lack a size.
      def self.dimensions_for(order)
        new([]).send(:dimensions, order)
      end

      def initialize(orders = self.class.orders)
        @orders = orders
      end

      def csv
        CSV.generate do |csv|
          csv << HEADERS
          @orders.each { |order| csv << row(order) }
        end
      end

      def row(order)
        dims = dimensions(order)
        [order.id, order.shipping_name.presence || order.customer_name, order.customer_email,
         (order.customer_phone if order.has_attribute?(:customer_phone)),
         order.shipping_line1, order.shipping_line2, order.shipping_city, order.shipping_state,
         order.shipping_postal_code, order.shipping_country, weight(order), *dims, contents(order),
         format("%.2f", order.total_cents / 100.0)].map { |cell| safe(cell) }
      end

      private

      # Blank when any line has no weight: a wrong weight buys the wrong postage, so better blank.
      def weight(order)
        weights = order.order_items.map { |item| item.try(:weight_oz) && item.weight_oz * item.quantity }
        return nil if weights.empty? || weights.any?(&:nil?)

        format("%g", weights.sum.to_f.round(2))
      end

      # One box size when every line agrees, otherwise blank for the owner to choose in Pirate Ship.
      def dimensions(order)
        sets = order.order_items.map { |item| %i[length_in width_in height_in].map { |key| item.try(key) } }.uniq
        return [nil, nil, nil] unless sets.size == 1 && sets.first.all?

        sets.first.map { |number| format("%g", number) }
      end

      def contents(order)
        order.order_items.map { |item| "#{item.quantity} x #{item.product_name}" }.join("; ")
      end

      # A spreadsheet runs text that starts with = + - @ as a formula. Names and notes come from shoppers.
      def safe(cell)
        text = cell.to_s
        text.match?(/\A[=+\-@\t\r]/) ? "'#{text}" : cell
      end
    end
  end
end
