# frozen_string_literal: true

require "csv"

module ParallexCms
  module Commerce
    # Reads a spreadsheet saved as CSV in the shop's catalog format and turns it into products and
    # options. It first reads the sheet without saving anything (so the owner can check it), then saves.
    #
    # One row is one buyable option. The item number (sku) says which option a row is, so the same
    # sheet can be loaded again later: rows whose sku already exists are skipped, or only their price
    # and stock are updated, and nothing the owner typed into a product (its name, description,
    # photos) is ever overwritten.
    class CatalogImport
      COLUMNS = {
        "sku" => "Item number. Required. Must be different for every row.",
        "product_name" => "Required. Rows with the same name become options of one product.",
        "brand" => "Optional.",
        "category" => "Optional. A shelf to group on, such as Lace front or Toppers. Write Wigs > Short wigs for a group inside a group.",
        "description" => "Optional.",
        "price" => "Price in dollars for the product, like 129.00. Required on the first row of a product.",
        "option1_name" => "Optional. What this choice is called, in your words: Color, Length, Material, Size.",
        "option1_value" => "The value for option1_name, such as Black or 14 in.",
        "option2_name" => "Optional. A second choice.",
        "option2_value" => "The value for option2_name.",
        "option3_name" => "Optional. A third choice.",
        "option3_value" => "The value for option3_name.",
        "option_price" => "Optional. Use only if this option costs different from the product price.",
        "stock" => "How many you have. Whole number, default 0. Ignored for items ordered from a supplier.",
        "supply" => "stocked (you keep it), supplier (you order it when it sells) or made_to_order (you make it when it sells). Default stocked.",
        "supplier" => "Required when supply is supplier.",
        "lead_days_min" => "Optional. Whole days until it ships or is ready: the shortest, such as 3 for \"3 to 5 days\".",
        "lead_days_max" => "Optional. The longest, such as 5. Leave both blank to say nothing.",
        "personalization" => "none, text (the buyer types a note), choices (the buyer picks from lists) or both (lists and a note, such as colors and a name). Default none.",
        "personalization_prompt" => "For text or both: what to ask for, such as Name for the coaster.",
        "choices" => "For choices or both: lists as Name: value | value, separated by semicolons. Example: Base color: Tan | Brown; Trim color: White | Cream. Write @palette to offer the shop's colors, or @palette:Woods for one group.",
        "photo_urls" => "Optional. Links (https://...) to the product's pictures, up to 6, separated by spaces or |. Loaded when the product is first made; photos you added yourself are never replaced.",
        "tags" => "Optional. Words separated by commas.",
        "weight_oz" => "Optional. Packed weight in ounces, used for shipping prices and Pirate Ship.",
        "taxable" => "yes or no. Whether sales tax applies. Default yes.",
        "active" => "yes or no. no hides it from the shop. Default yes."
      }.freeze
      # Older sheets used the column order_type and the word made_here. They still load.
      COLUMN_ALIASES = { "order_type" => "supply" }.freeze
      SUPPLY_ALIASES = { "made_here" => "made_to_order" }.freeze
      MAX_ROWS = 2000

      Row = Struct.new(:line, :sku, :product_name, :action, :message, :data, keyword_init: true) do
        def error?
          action == :error
        end
      end

      Result = Struct.new(:rows, :fatal, keyword_init: true) do
        def counts
          rows.group_by(&:action).transform_values(&:size)
        end

        def errors?
          fatal.present? || rows.any?(&:error?)
        end
      end

      # A sample sheet the owner can start from.
      def self.template_csv
        CSV.generate do |csv|
          csv << COLUMNS.keys
          [
            { "sku" => "BOB-BLK-12", "product_name" => "Classic bob", "brand" => "Acme", "category" => "Lace front",
              "description" => "Soft, easy to wear.", "price" => "129.00", "option1_name" => "Color", "option1_value" => "Black",
              "option2_name" => "Length", "option2_value" => "12 in", "stock" => "3", "supply" => "stocked",
              "lead_days_min" => "1", "lead_days_max" => "2", "active" => "yes" },
            { "sku" => "BOB-BRN-12", "product_name" => "Classic bob", "option1_name" => "Color", "option1_value" => "Brown",
              "option2_name" => "Length", "option2_value" => "12 in", "stock" => "2", "active" => "yes" },
            { "sku" => "LONG-BLD-20", "product_name" => "Long wave", "brand" => "Acme", "category" => "Toppers", "price" => "249.00",
              "option1_name" => "Color", "option1_value" => "Blonde", "option2_name" => "Length", "option2_value" => "20 in",
              "supply" => "supplier", "supplier" => "Acme Hair", "lead_days_min" => "5", "lead_days_max" => "10", "active" => "yes" },
            { "sku" => "COASTER-STD", "product_name" => "Custom coaster", "category" => "Seasonal", "description" => "Printed here.",
              "price" => "12.00", "supply" => "made_to_order", "lead_days_min" => "3", "lead_days_max" => "5",
              "personalization" => "choices", "choices" => "Base color: Tan | Brown; Trim color: White | Cream", "active" => "yes" }
          ].each { |row| csv << COLUMNS.keys.map { |column| row[column] } }
        end
      end

      MAX_PHOTO_LINKS = 6

      # What did not load: [[product name, link, reason], ...]. Read it after apply!.
      attr_reader :photo_problems

      def initialize(text, update_existing: false, photo_fetcher: nil)
        @text = text.to_s.sub(/\A\uFEFF/, "")
        @update_existing = update_existing
        @photo_fetcher = photo_fetcher
        @photo_problems = []
      end

      # Reads and checks the sheet. Saves nothing.
      def preview
        table = parse
        return table if table.is_a?(Result)

        seen_skus = {}
        first_price = {}
        rows = table.each_with_index.map do |raw, index|
          check(raw.to_h.transform_values { |v| v.to_s.strip }, index + 2, seen_skus, first_price)
        end
        Result.new(rows: rows)
      end

      # Saves what preview found fine. Returns counts. Rows with errors are left out.
      def apply!
        result = preview
        return result if result.fatal

        counts = Hash.new(0)
        ActiveRecord::Base.transaction do
          result.rows.each do |row|
            next if row.error? || row.action == :skip

            row.action == :update ? update_option(row) : create_option(row)
            counts[row.action] += 1
          end
        end
        counts
      end

      private

      def parse
        table = CSV.parse(@text, headers: true, header_converters: ->(h) { column_name(h) })
        missing = %w[sku product_name] - table.headers.compact
        return Result.new(rows: [], fatal: "The sheet has no #{missing.join(' or ')} column. Start from the template.") if missing.any?
        return Result.new(rows: [], fatal: "The sheet has no rows.") if table.empty?
        return Result.new(rows: [], fatal: "The sheet has more than #{MAX_ROWS} rows. Load it in parts.") if table.size > MAX_ROWS

        table
      rescue CSV::MalformedCSVError => e
        Result.new(rows: [], fatal: "The file could not be read as a CSV (#{e.message}). Save the sheet as CSV and try again.")
      end

      def check(data, line, seen_skus, first_price)
        sku = data["sku"].to_s
        name = data["product_name"].to_s
        problem =
          if sku.empty? then "Item number is blank."
          elsif name.empty? then "Product name is blank."
          elsif seen_skus[sku.downcase] then "Item number #{sku} is used on line #{seen_skus[sku.downcase]} too."
          end
        seen_skus[sku.downcase] ||= line unless sku.empty?
        problem ||= value_problem(data, name, first_price)
        return row(line, data, :error, problem) if problem

        existing = Variant.find_by(sku: sku) if sku.present?
        if existing
          return row(line, data, :skip, "Already in the shop. Left alone.") unless @update_existing

          row(line, data, :update, "Price and stock will be updated.")
        else
          row(line, data, :create, product_exists?(name) ? "Added as an option of #{name}." : "New product.")
        end
      end

      def value_problem(data, name, first_price)
        return "supply must be stocked, supplier or made_to_order." unless Product::SUPPLIES.include?(supply(data))
        return "A supplier name is needed when supply is supplier." if supply(data) == "supplier" && data["supplier"].to_s.empty?
        return "lead_days_min and lead_days_max must be whole numbers of days." unless lead_days_ok?(data)
        problem = personalization_problem(data)
        return problem if problem
        return "stock must be a whole number." unless data["stock"].to_s.empty? || data["stock"].match?(/\A\d+\z/)
        (1..Variant::MAX_OPTIONS).each do |i|
          next if data["option#{i}_name"].to_s.empty? == data["option#{i}_value"].to_s.empty?

          return "option#{i}_name and option#{i}_value must both be filled in, or both left blank."
        end
        problem = photo_links_problem(data)
        return problem if problem
        return "weight_oz must be a number of ounces." unless data["weight_oz"].to_s.empty? || data["weight_oz"].match?(/\A\d+(\.\d+)?\z/)
        return "taxable must be yes or no." unless data["taxable"].to_s.empty? || %w[yes no].include?(data["taxable"].downcase)
        return "active must be yes or no." unless data["active"].to_s.empty? || %w[yes no].include?(data["active"].downcase)
        return "option_price is not a price like 129.00." if data["option_price"].to_s != "" && dollars(data["option_price"]).nil?

        key = name.downcase
        price = data["price"].to_s
        return "price is not a price like 129.00." if price != "" && dollars(price).nil?

        first_price[key] = true if price != ""
        return "A price is needed on the first row of #{name}." if !first_price[key] && !product_exists?(name)

        nil
      end

      def row(line, data, action, message)
        Row.new(line: line, sku: data["sku"], product_name: data["product_name"], action: action, message: message, data: data)
      end

      def column_name(header)
        name = header.to_s.strip.downcase.tr(" ", "_")
        COLUMN_ALIASES.fetch(name, name)
      end

      def supply(data)
        value = data["supply"].to_s.downcase
        value.empty? ? "stocked" : SUPPLY_ALIASES.fetch(value, value)
      end

      def personalization(data)
        data["personalization"].to_s.downcase.presence || "none"
      end

      def personalization_problem(data)
        mode = personalization(data)
        return "personalization must be none, text, choices or both." unless Product::PERSONALIZATIONS.include?(mode)
        return if mode == "none"
        return "Run the shop upgrade before using personalization in a sheet (bin/rails generate parallex_cms:commerce:upgrade)." if
          %w[choices both].include?(mode) && !Product.column_names.include?("personalization_choices")
        return if mode == "text"

        probe = Product.new(personalization: "choices", personalization_choices_text: data["choices"])
        probe.valid?
        message = probe.errors[:personalization_choices].first
        message && "choices #{message}."
      end

      def photo_links(data)
        data["photo_urls"].to_s.split(/[\s|]+/).reject(&:empty?)
      end

      def photo_links_problem(data)
        links = photo_links(data)
        return if links.empty?
        return "photo_urls can hold at most #{MAX_PHOTO_LINKS} links." if links.size > MAX_PHOTO_LINKS

        bad = links.find { |link| !link.match?(%r{\Ahttps://[^/\s]+}i) }
        bad && "photo_urls must be https:// links (not #{bad.truncate(40)})."
      end

      def attach_photos(product, data)
        return unless product.respond_to?(:photos)

        photo_links(data).first(MAX_PHOTO_LINKS).each do |link|
          photo = (@photo_fetcher || PhotoFetcher).fetch(link)
          product.photos.attach(io: photo.io, filename: photo.filename, content_type: photo.content_type)
        rescue PhotoFetcher::Error => e
          @photo_problems << [product.name, link, e.message]
        end
      end

      def lead_days_ok?(data)
        values = data.values_at("lead_days_min", "lead_days_max").map(&:to_s).reject(&:empty?)
        return false unless values.all? { |v| v.match?(/\A\d+\z/) }

        values.size < 2 || values.last.to_i >= values.first.to_i
      end

      def dollars(text)
        ParallexCms::Commerce.dollars_to_cents(text.to_s.delete("$,"))
      end

      def product_exists?(name)
        Product.where("lower(name) = ?", name.downcase).exists?
      end

      def create_option(row)
        data = row.data
        product = Product.where("lower(name) = ?", data["product_name"].downcase).first || create_product(data)
        product.variants.create!(variant_attributes(data, product))
      end

      def create_product(data)
        attrs = { name: data["product_name"], brand: data["brand"].presence, description: data["description"].presence,
                  base_price_cents: dollars(data["price"]), active: data["active"].to_s.downcase != "no" }
        attrs[:category_path] = data["category"].presence if Product.column_names.include?("category")
        if Product.column_names.include?("tags")
          attrs[:tags_text] = data["tags"] if data["tags"].present?
          attrs[:weight_oz] = data["weight_oz"].to_f if data["weight_oz"].to_s.match?(/\A\d+(\.\d+)?\z/)
          attrs[:taxable] = data["taxable"].to_s.downcase != "no"
        end
        type = supply(data)
        attrs[:made_to_order] = type != "stocked" if Product.column_names.include?("made_to_order")
        attrs[:supplier] = (data["supplier"] if type == "supplier") if Product.column_names.include?("supplier")
        if Product.column_names.include?("lead_days_min")
          attrs[:lead_days_min] = data["lead_days_min"].presence&.to_i
          attrs[:lead_days_max] = data["lead_days_max"].presence&.to_i
        end
        Product.new(attrs.compact).tap do |product|
          product.personalization = personalization(data)
          product.personalization_prompt = data["personalization_prompt"].presence if product.has_attribute?(:personalization_prompt)
          product.personalization_choices_text = data["choices"] if %w[choices both].include?(personalization(data))
          product.save!
          attach_photos(product, data)
        end
      end

      def variant_attributes(data, product)
        stock = product.made_to_order ? 0 : data["stock"].to_i
        { sku: data["sku"], options: options_from(data),
          price_cents: data["option_price"].present? ? dollars(data["option_price"]) : nil, stock_quantity: stock }
      end

      def options_from(data)
        (1..Variant::MAX_OPTIONS).each_with_object({}) do |i, hash|
          name = data["option#{i}_name"].to_s
          hash[name] = data["option#{i}_value"].to_s unless name.empty?
        end
      end

      # Only what is about the option itself. The product's own fields are never touched.
      def update_option(row)
        data = row.data
        variant = Variant.find_by!(sku: data["sku"])
        changes = {}
        changes[:price_cents] = dollars(data["option_price"]) if data["option_price"].present?
        changes[:stock_quantity] = data["stock"].to_i if data["stock"].present? && !variant.product.made_to_order
        variant.update!(changes) if changes.any?
      end
    end
  end
end
