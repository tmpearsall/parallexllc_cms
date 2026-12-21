# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Importers
      # WooCommerce's product CSV export: simple products, variable products with their variations.
      # Grouped and link-out products are left out and listed in the notes.
      class WooCommerce
        SIGNATURE = %w[type sku name].freeze

        def initialize(text)
          @table = CSV.parse(text, headers: true, liberal_parsing: true)
          @notes = []
          @skipped = Hash.new(0)
        end

        def convert
          parents = @table.select { |row| %w[simple variable].include?(row["Type"].to_s.strip.downcase) }
          variations = @table.select { |row| row["Type"].to_s.strip.downcase == "variation" }
          @table.each { |row| @skipped[row["Type"].to_s.strip.downcase] += 1 if %w[grouped external].include?(row["Type"].to_s.strip.downcase) }

          rows = parents.flat_map { |row| row["Type"].to_s.strip.downcase == "variable" ? variable_rows(row, variations) : [simple_row(row)] }
          @skipped.each { |type, count| @notes << "#{count} #{type} #{'product'.pluralize(count)} left out. Add #{count == 1 ? 'it' : 'them'} by hand." }
          @notes.unshift("Read #{parents.size} #{'product'.pluralize(parents.size)} from a WooCommerce export. Pictures are not copied; add them on each product.")
          @notes << "Some items have no stock count, so they are loaded with 0 in stock. Set the real number after loading." if @stockless
          Converted.new(text: Importers.csv_for(rows.compact), source: "WooCommerce", notes: @notes)
        end

        private

        def simple_row(row)
          product_fields(row).merge("sku" => sku_for(row), "price" => price(row), "stock" => stock(row), "weight_oz" => weight_oz(row))
        end

        def variable_rows(parent, variations)
          kids = variations.select { |v| belongs_to?(v, parent) }
          return [] if kids.empty?

          kids.each_with_index.map do |kid, i|
            base = i.zero? ? product_fields(parent) : { "product_name" => parent["Name"].to_s.strip, "active" => active(parent) }
            base.merge("sku" => sku_for(kid), "price" => (price(kid) if i.zero?), "option_price" => (price(kid) unless i.zero? || price(kid) == price(kids.first)),
                       "stock" => stock(kid), "weight_oz" => weight_oz(kid) || weight_oz(parent)).merge(attribute_options(kid, parent))
          end
        end

        def belongs_to?(variation, parent)
          ref = variation["Parent"].to_s.strip
          ref == parent["SKU"].to_s.strip && ref != "" || ref == "id:#{parent['ID']}" || ref == parent["ID"].to_s.strip && ref != ""
        end

        def product_fields(row)
          { "product_name" => row["Name"].to_s.strip, "category" => row["Categories"].to_s.split(",").first.to_s.strip.presence,
            "description" => Importers.plain(row["Description"].presence || row["Short description"]).presence,
            "tags" => row["Tags"].presence, "taxable" => (row["Tax status"].to_s.strip.empty? ? nil : (row["Tax status"].to_s.strip.downcase == "taxable" ? "yes" : "no")),
            "active" => active(row) }
        end

        def attribute_options(kid, parent)
          result = {}
          (1..3).each do |i|
            name = kid["Attribute #{i} name"].presence || parent["Attribute #{i} name"]
            value = kid["Attribute #{i} value(s)"].to_s.split(",").first.to_s.strip
            next if name.to_s.strip.empty? || value.empty?

            result["option#{i}_name"] = name.strip
            result["option#{i}_value"] = value
          end
          result
        end

        def sku_for(row)
          row["SKU"].to_s.strip.presence || "woo-#{row['ID']}"
        end

        def price(row)
          Importers.price_text(row["Sale price"].presence || row["Regular price"])
        end

        def stock(row)
          value = row["Stock"].to_s.strip
          return value if value.match?(/\A\d+\z/)

          @stockless = true
          "0"
        end

        def weight_oz(row)
          header = row.headers.find { |h| h.to_s.downcase.start_with?("weight") }
          value = row[header].to_s.strip if header
          return nil unless value&.match?(/\A\d+(\.\d+)?\z/) && value.to_f.positive?

          unit = header.to_s[/\((\w+)\)/, 1].to_s.downcase
          factor = { "lbs" => 16.0, "lb" => 16.0, "oz" => 1.0, "kg" => 35.274, "g" => 0.035274 }.fetch(unit, 1.0)
          format("%.2f", value.to_f * factor).sub(/\.?0+\z/, "")
        end

        def active(row)
          row["Published"].to_s.strip == "0" || row["Published"].to_s.strip == "-1" ? "no" : "yes"
        end
      end
    end
  end
end
