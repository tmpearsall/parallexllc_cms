# frozen_string_literal: true

require "csv"

module ParallexCms
  module Commerce
    # Reads tracking numbers back, from a file Pirate Ship gave you or lines you pasted, and marks
    # those orders shipped. It shows what it will do first and only changes orders when told to.
    #
    # Columns are found by their heading, so the order of columns does not matter. With no heading
    # row, each line is: order number, tracking number, and optionally the carrier.
    class TrackingImport
      Row = Struct.new(:line, :order, :tracking, :carrier, :state, :note, keyword_init: true) do
        def ready? = state == :ready
      end

      ORDER_HEADINGS = ["order id", "order", "order number", "order no", "order", "reference", "reference number", "order #"].freeze
      TRACKING_HEADINGS = ["tracking number", "tracking", "tracking no", "tracking code", "tracking #"].freeze
      CARRIER_HEADINGS = %w[carrier service carrier\ service shipping\ carrier].freeze
      MAX_ROWS = 2_000

      def initialize(text)
        @text = text.to_s
      end

      def rows
        @rows ||= parse
      end

      def fatal
        return "There is nothing to read. Paste lines or choose a file." if @text.strip.empty?
        return "Too many rows at once. Send the file in parts of #{MAX_ROWS} or fewer." if rows.size > MAX_ROWS

        nil
      end

      def ready_rows = rows.select(&:ready?)

      # Marks each ready row's order shipped. Returns the orders that were shipped.
      def apply!
        ready_rows.filter_map do |row|
          row.order.reload
          row.order if row.order.ship(tracking_number: row.tracking, tracking_carrier: row.carrier)
        end
      end

      def self.carrier_for(tracking)
        number = tracking.to_s.delete(" ")
        case number
        when /\A1Z[0-9A-Z]{16}\z/i then "UPS"
        when /\A9[2345]\d{18,24}\z/, /\A[A-Z]{2}\d{9}US\z/i then "USPS"
        when /\A\d{12}\z|\A\d{15}\z/ then "FedEx"
        end
      end

      private

      def parse
        table = CSV.parse(@text.strip, liberal_parsing: true, skip_blanks: true)
        return [] if table.empty?

        header = table.first.map { |cell| normalise(cell) }
        order_col = header.index { |h| ORDER_HEADINGS.include?(h) }
        tracking_col = header.index { |h| TRACKING_HEADINGS.include?(h) }
        if order_col && tracking_col
          carrier_col = header.index { |h| CARRIER_HEADINGS.include?(h) }
          table.drop(1).each_with_index.map { |cells, i| build(i + 2, cells[order_col], cells[tracking_col], carrier_col && cells[carrier_col]) }
        elsif header.first.to_s.match?(/\d/) && table.first.size >= 2
          table.each_with_index.map { |cells, i| build(i + 1, cells[0], cells[1], cells[2]) }
        else
          [Row.new(line: 1, state: :bad, note: "I could not find an order column and a tracking column. Use headings like Order ID and Tracking Number, or paste lines of: order number, tracking number.")]
        end
      end

      def normalise(cell)
        cell.to_s.downcase.gsub(/[^a-z0-9#]+/, " ").strip
      end

      def build(line, order_cell, tracking_cell, carrier_cell)
        tracking = tracking_cell.to_s.strip
        carrier = carrier_cell.to_s.strip.presence || self.class.carrier_for(tracking)
        id = order_cell.to_s[/\d+/]
        return Row.new(line: line, tracking: tracking, state: :skip, note: "No order number.") unless id

        order = Order.find_by(id: id)
        return Row.new(line: line, tracking: tracking, state: :missing, note: "Order ##{id} was not found.") unless order

        row = Row.new(line: line, order: order, tracking: tracking, carrier: carrier)
        if tracking.empty?
          row.state, row.note = :skip, "No tracking number on this line."
        elsif order.fulfilled?
          row.state, row.note = :already, "Already shipped."
        elsif !(order.paid? || order.in_production?)
          row.state, row.note = :not_ready, "Order is #{order.status_label.downcase}, so it can't be marked shipped."
        else
          row.state, row.note = :ready, "Will be marked shipped."
        end
        row
      end
    end
  end
end
