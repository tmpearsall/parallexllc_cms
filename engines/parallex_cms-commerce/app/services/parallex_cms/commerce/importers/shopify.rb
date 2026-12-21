# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Importers
      # Shopify's "Export products" CSV. One product is several rows: the first carries the product, the
      # rest are more options or more pictures. Pictures are not copied; add them on each product.
      class Shopify
        SIGNATURE = %w[handle title variant\ sku].freeze

        def initialize(text)
          @table = CSV.parse(text, headers: true, liberal_parsing: true)
          @notes = []
          @used_skus = {}
        end

        def convert
          products = @table.group_by { |row| row["Handle"].to_s.strip }.reject { |handle, _| handle.empty? }
          rows = products.flat_map { |handle, lines| product_rows(handle, lines) }
          @notes.unshift("Read #{products.size} #{'product'.pluralize(products.size)} from a Shopify export. Pictures are not copied; add them on each product.")
          Converted.new(text: Importers.csv_for(rows), source: "Shopify", notes: @notes)
        end

        private

        def product_rows(handle, lines)
          head = lines.find { |line| line["Title"].present? } || lines.first
          buyable = lines.select { |line| line["Variant Price"].present? || line["Variant SKU"].present? || line["Option1 Value"].present? }
          buyable = [head] if buyable.empty?
          base_price = Importers.price_text(buyable.first["Variant Price"])
          buyable.each_with_index.map { |line, i| row_for(handle, head, line, i, base_price) }
        end

        def row_for(handle, head, line, index, base_price)
          price = Importers.price_text(line["Variant Price"])
          row = {
            "sku" => unique_sku(handle, line), "product_name" => head["Title"].to_s.strip,
            "price" => (base_price if index.zero?),
            "option_price" => (price if price && price != base_price),
            "stock" => line["Variant Inventory Qty"].to_s.strip.match?(/\A\d+\z/) ? line["Variant Inventory Qty"].strip : "0",
            "weight_oz" => grams_to_oz(line["Variant Grams"]), "taxable" => yes_no(line["Variant Taxable"]),
            "active" => active?(head) ? "yes" : "no"
          }
          if index.zero?
            row.merge!("brand" => head["Vendor"].presence, "category" => head["Type"].presence || head["Product Category"].to_s.split(">").last&.strip.presence,
                       "description" => Importers.plain(head["Body (HTML)"]).presence, "tags" => head["Tags"].presence)
          end
          row.merge!(options(line))
        end

        def options(line)
          result = {}
          (1..3).each do |i|
            name = line["Option#{i} Name"].to_s.strip
            value = line["Option#{i} Value"].to_s.strip
            next if name.empty? || value.empty? || value == "Default Title"

            result["option#{i}_name"] = name
            result["option#{i}_value"] = value
          end
          result
        end

        # Shops reuse one SKU on several products (a pair of lookalike styles, say). Our sheet needs a different
        # item number on every row, so a repeat gets the product's handle added, and the owner is told.
        def unique_sku(handle, line)
          sku = line["Variant SKU"].to_s.strip
          values = (1..3).map { |i| Importers.slug(line["Option#{i} Value"]) }.reject { |v| v.empty? || v == "default-title" }
          if sku.empty?
            sku = [handle, *values].join("-")
            @notes << "#{handle} had no item number on a row, so #{sku} was made up."
          end
          if @used_skus.key?(sku.downcase)
            other = @used_skus[sku.downcase]
            fixed = other == handle ? [sku, *values].join("-") : "#{sku}-#{handle}"
            @notes << "Item number #{sku} was on more than one #{other == handle ? 'row' : 'product'} (#{[other, handle].uniq.join(' and ')}), so #{fixed} is used here."
            sku = fixed
          end
          count = 1
          base = sku
          while @used_skus.key?(sku.downcase)
            count += 1
            sku = "#{base}-#{count}"
          end
          @used_skus[sku.downcase] = handle
          sku
        end

        def grams_to_oz(grams)
          number = grams.to_s.strip
          number.match?(/\A\d+(\.\d+)?\z/) && number.to_f.positive? ? format("%.2f", number.to_f / 28.3495).sub(/\.?0+\z/, "") : nil
        end

        def yes_no(value)
          return nil if value.to_s.strip.empty?

          value.to_s.strip.downcase == "true" ? "yes" : "no"
        end

        def active?(head)
          published = head["Published"].to_s.strip.downcase
          status = head["Status"].to_s.strip.downcase
          published != "false" && (status.empty? || status == "active")
        end
      end
    end
  end
end
