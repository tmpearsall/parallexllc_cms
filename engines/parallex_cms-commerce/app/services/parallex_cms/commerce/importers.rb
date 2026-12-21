# frozen_string_literal: true

require "csv"
require "cgi"

module ParallexCms
  module Commerce
    # Reads a product export from another shop and turns it into this shop's own sheet, which
    # CatalogImport then checks and loads like any other. Nothing here saves anything.
    #
    # Importers.convert(text) -> Converted. A sheet already in our format passes through untouched.
    module Importers
      Converted = Struct.new(:text, :source, :notes, keyword_init: true)

      OUR_HEADERS = %w[sku product_name].freeze

      def self.convert(text)
        text = text.to_s.sub(/\A\uFEFF/, "")
        headers = first_headers(text)
        if (headers & Shopify::SIGNATURE) == Shopify::SIGNATURE
          Shopify.new(text).convert
        elsif (headers & WooCommerce::SIGNATURE) == WooCommerce::SIGNATURE
          WooCommerce.new(text).convert
        else
          Converted.new(text: text, source: nil, notes: [])
        end
      rescue CSV::MalformedCSVError
        Converted.new(text: text, source: nil, notes: []) # CatalogImport reports a file it cannot read
      end

      def self.first_headers(text)
        CSV.parse_line(text.lines.first.to_s, liberal_parsing: true)&.map { |h| h.to_s.strip.downcase } || []
      rescue CSV::MalformedCSVError
        []
      end

      # Plain text from the HTML a shop stores descriptions in.
      def self.plain(html)
        CGI.unescapeHTML(html.to_s.gsub(%r{</(p|div|li|h\d)>|<br\s*/?>}i, "\n").gsub(/<[^>]+>/, " ")).gsub(/[ \t]+/, " ").gsub(/\n\s*\n+/, "\n").strip
      end

      def self.slug(text)
        text.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
      end

      def self.csv_for(rows)
        CSV.generate do |csv|
          csv << CatalogImport::COLUMNS.keys
          rows.each { |row| csv << CatalogImport::COLUMNS.keys.map { |key| row[key] } }
        end
      end

      def self.price_text(value)
        number = value.to_s.delete("$, ").strip
        number.match?(/\A\d+(\.\d+)?\z/) ? format("%.2f", number.to_f) : nil
      end
    end
  end
end

require_relative "importers/shopify"
require_relative "importers/woo_commerce"
