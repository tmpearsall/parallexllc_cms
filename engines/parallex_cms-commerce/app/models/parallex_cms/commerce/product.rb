# frozen_string_literal: true

module ParallexCms
  module Commerce
    class Product < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      # How the shop gets the item to the buyer.
      #   stocked       the shop keeps it on the shelf and counts it
      #   supplier      the shop orders it from a supplier when it sells (the card is held until confirmed)
      #   made_to_order the shop makes it when it sells, so there is no stock to run out of
      SUPPLIES = %w[stocked supplier made_to_order].freeze

      # What a buyer can add to an item.
      #   none     nothing
      #   text     a box they type in, labelled with personalization_prompt ("Name for the coaster")
      #   choices  pick one value from each list the shop sets up ("Base color": Tan, Brown)
      #   both     the lists above and the typed box (colors and a name on one coaster)
      PERSONALIZATIONS = %w[none text choices both].freeze
      MAX_CHOICE_LISTS = 4
      MAX_CHOICE_VALUES = 20

      has_many :variants, dependent: :destroy
      has_many :reviews, dependent: :destroy
      belongs_to :package_profile, class_name: "ParallexCms::Commerce::PackageProfile", optional: true
      belongs_to :return_rule, class_name: "ParallexCms::Commerce::ReturnRule", optional: true
      # The old free-text category stays in the category column; this is the nested group.
      belongs_to :shop_category, class_name: "ParallexCms::Commerce::Category", foreign_key: :category_id, optional: true
      has_many_attached :photos
      # What a buyer gets after paying, for a "digital" product.
      has_one_attached :download

      # physical: shipped. digital: a file the buyer downloads after paying. external: sold somewhere else,
      # so the page links out and there is no cart.
      PRODUCT_TYPES = %w[physical digital external].freeze

      validates :name, presence: true
      validates :product_type, inclusion: { in: PRODUCT_TYPES }, if: -> { has_attribute?(:product_type) }
      validate :type_is_complete, if: -> { has_attribute?(:product_type) }
      before_validation { self.category = category.to_s.squish.presence if has_attribute?(:category) }
      before_validation :clear_supplier_unless_supplied
      validates :base_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      validates :lead_days_min, :lead_days_max,
                numericality: { only_integer: true, greater_than_or_equal_to: 0, allow_nil: true },
                if: :lead_time_columns?
      validate :lead_days_in_order
      validate :supply_is_known_and_complete
      before_validation :tidy_personalization
      before_validation :tidy_seo_text
      validates :meta_title, length: { maximum: 120 }, if: -> { has_attribute?(:meta_title) }
      validates :meta_description, length: { maximum: 320 }, if: -> { has_attribute?(:meta_description) }
      validates :photo_alt, length: { maximum: 160 }, if: -> { has_attribute?(:photo_alt) }
      validate :personalization_is_known_and_complete
      validate :materials_are_sensible
      after_save { @supply_requested = nil }

      scope :active, -> { where(active: true) }

      def product_type_name
        has_attribute?(:product_type) ? product_type : "physical"
      end

      def purchasable? = product_type_name != "external"
      def digital? = product_type_name == "digital"

      # "Wigs > Short wigs" on the form. Saves the group, and keeps the plain category text in step
      # so the shop's category links keep working.
      def category_path
        has_attribute?(:category) ? category : nil
      end

      def category_path=(text)
        path = text.to_s.split(">").map(&:squish).reject(&:empty?).first(2).join(" > ")
        if path.empty?
          self.category = nil
          self.category_id = nil if has_attribute?(:category_id)
        elsif has_attribute?(:category_id) && Category.table_exists?
          group = Category.from_path(path)
          self.category = group.path_name
          self.category_id = group.id
        else
          self.category = path
        end
      end

      def tags_text = Array(tags).join(", ")

      # What search engines read for this product (see ProductSeo).
      def seo(site_name: nil) = ProductSeo.new(self, site_name: site_name)

      def tags_text=(text)
        self.tags = text.to_s.split(/[,;\n]/).map(&:squish).reject(&:empty?).map { |t| t.first(40) }.uniq.first(20)
      end

      # What goes in the parcel. The product's own numbers win; otherwise the saved box's.
      def shipping_weight_oz
        (has_attribute?(:weight_oz) && weight_oz) || package_profile&.weight_oz
      end

      def shipping_dimensions
        %i[length_in width_in height_in].to_h { |key| [key, (has_attribute?(key) && self[key]) || package_profile&.public_send(key)] }
      end

      def self.categories
        return [] unless column_names.include?("category")

        active.where.not(category: [nil, ""]).distinct.order(:category).pluck(:category)
      end

      # Ordered from a supplier when someone buys it, rather than kept on the shelf.
      def supplier_ordered?
        has_attribute?(:supplier) && made_to_order && supplier.to_s.strip != ""
      end

      # One of SUPPLIES. Worked out from the made_to_order flag and the supplier name, so shops that
      # were set up before this existed keep working with no data change.
      def supply
        return @supply_requested if @supply_requested
        return "supplier" if supplier_ordered?

        has_attribute?(:made_to_order) && made_to_order ? "made_to_order" : "stocked"
      end

      def supply=(value)
        value = value.to_s.strip
        return if value.empty?

        @supply_requested = value
        self.made_to_order = value != "stocked" if SUPPLIES.include?(value) && has_attribute?(:made_to_order)
      end

      # One of PERSONALIZATIONS. A product saved before there were three kinds, with only the old on/off
      # flag, reads as "text".
      def personalization
        return personalization_mode if has_attribute?(:personalization_mode) && personalization_mode.present?

        personalization_enabled ? "text" : "none"
      end

      def personalization=(value)
        value = value.to_s.strip
        return if value.empty?

        if has_attribute?(:personalization_mode)
          self.personalization_mode = value
        elsif PERSONALIZATIONS.include?(value)
          self.personalization_enabled = value != "none"
        end
      end

      # The label above the typed box.
      def personalization_label
        (has_attribute?(:personalization_prompt) && personalization_prompt.presence) || "Personalization"
      end

      # The lists a buyer picks from: [{"name" => "Base color", "values" => ["Tan", "Brown"]}]. Empty unless
      # personalization is "choices".
      # When the buyer has picked a material, a color list that does not name its own material is narrowed to
      # the colors the shop has mapped to that material.
      def personalization_choice_lists(material: nil)
        return [] unless %w[choices both].include?(personalization) && has_attribute?(:personalization_choices)

        Array(personalization_choices).each_with_index.map { |list, index| with_palette(list, material, joined: index.positive?) }
      end

      # The materials this product is offered in, as the owner set them: [{"name" => "PETG", "note" => "..."}].
      def material_options
        return [] unless has_attribute?(:materials_offered)

        Array(materials_offered).filter_map do |item|
          name = item["name"].to_s.squish
          { "name" => name, "note" => item["note"].to_s.squish } unless name.empty?
        end
      end

      def material_names
        material_options.map { |item| item["name"] }
      end

      def offers_materials?
        material_options.any?
      end

      # More than one, so the buyer has to pick. A single material is simply recorded.
      def chooses_material?
        material_options.size > 1
      end

      # The material's name as the owner wrote it, or nil when it is not one this product offers. A product
      # with a single material always answers with it.
      def material_for(name)
        return material_names.first if material_names.size == 1

        material_names.find { |candidate| candidate.casecmp?(name.to_s.squish) }
      end

      # "PLA: Best for indoors", one per line, for the owner's form.
      def materials_text
        material_options.map { |item| item["note"].empty? ? item["name"] : "#{item['name']}: #{item['note']}" }.join("\n")
      end

      def materials_text=(text)
        return unless has_attribute?(:materials_offered)

        seen = []
        self.materials_offered = text.to_s.split(/\r?\n/).filter_map do |line|
          name, note = line.split(":", 2).map { |part| part.to_s.squish }
          next if name.blank? || seen.include?(name.downcase)

          seen << name.downcase
          { "name" => name, "note" => note.to_s }
        end
      end

      # The picks that are special order for the chosen material, as "Base color: Navy". Special order means
      # the shop has to order the filament in, so the job becomes a quote instead of an add to cart.
      def special_order_picks(picks, material)
        picks = (picks || {}).to_h
        personalization_choice_lists(material: material).filter_map do |list|
          pick = picks[list["name"]]
          "#{list['name']}: #{pick}" if pick.present? && Array(list["special"]).include?(pick)
        end
      end

      # The same lists as the shop owner types them, one per line: "Base color: Tan | Brown | Black".
      def personalization_choices_text
        return "" unless has_attribute?(:personalization_choices)

        Array(personalization_choices).map { |list| "#{list['name']}: #{Array(list['values']).join(' | ')}" }.join("\n")
      end

      def personalization_choices_text=(text)
        self.personalization_choices = self.class.parse_choices(text) if has_attribute?(:personalization_choices)
      end

      # "Base color: Tan | Brown; Trim color: White, Cream" (lines work too) -> the lists. Values are split
      # on | when the line has one, and on commas otherwise.
      def self.parse_choices(text)
        text.to_s.split(/[\n;]/).map(&:strip).reject(&:empty?).map do |line|
          name, values = line.split(":", 2)
          separator = values.to_s.include?("|") ? "|" : ","
          { "name" => name.to_s.squish, "values" => values.to_s.split(separator).map(&:squish).reject(&:empty?).uniq }
        end
      end

      # The rule that applies to this product: the one picked on it, else the shop's default. Nil when the
      # shop has not set any up (or has not run the upgrade), and then nothing is said about returns.
      def effective_return_rule
        return nil unless has_attribute?(:return_rule_id)

        return_rule || ReturnRule.default_rule
      end

      def return_summary
        effective_return_rule&.summary
      end

      # "Ships in 3 to 5 days", "Ready the same day". Nil when the shop does not give a lead time.
      def lead_time_text
        return unless lead_time_columns? && (lead_days_min || lead_days_max)

        low = lead_days_min || lead_days_max
        high = lead_days_max || lead_days_min
        span =
          if high.zero? then "the same day"
          elsif ShopSetting.lead_time_unit == "weeks" then lead_span_in_weeks(low, high)
          elsif low == high then "in #{low} #{low == 1 ? 'day' : 'days'}"
          else "in #{low} to #{high} days"
          end
        "#{supply == 'stocked' ? 'Ships' : 'Ready'} #{span}"
      end

      # 28 to 42 days reads "in 4 to 6 weeks". Never rounds down to nothing: a few days is "in 1 week".
      def lead_span_in_weeks(low, high)
        low_weeks = [(low / 7.0).round, 1].max
        high_weeks = [(high / 7.0).round, 1].max
        return "in #{low_weeks} #{low_weeks == 1 ? 'week' : 'weeks'}" if low_weeks == high_weeks

        "in #{low_weeks} to #{high_weeks} weeks"
      end
      private :lead_span_in_weeks

      # The admin form works in dollars; the table stores whole cents.
      def price_dollars
        base_price_cents && format("%.2f", base_price_cents / 100.0)
      end

      def price_dollars=(value)
        self.base_price_cents = ParallexCms::Commerce.dollars_to_cents(value)
      end

      private

      def type_is_complete
        if product_type == "external" && external_url.to_s !~ %r{\Ahttps?://[^\s]+\z}i
          errors.add(:external_url, "must be a web address starting with http:// or https://")
        end
        errors.add(:download, "must be attached before a downloadable product can be sold") if product_type == "digital" && active && persisted? && !download.attached?
      end

      def lead_time_columns?
        has_attribute?(:lead_days_min) && has_attribute?(:lead_days_max)
      end

      # A supplier name only means something when the item is ordered from that supplier.
      def clear_supplier_unless_supplied
        self.supplier = nil if @supply_requested && @supply_requested != "supplier" && has_attribute?(:supplier)
      end

      # Keeps the old on/off flag true to the new setting, and drops lists and a prompt that no longer apply.
      def tidy_personalization
        return unless has_attribute?(:personalization_mode) && personalization_mode.present?

        self.personalization_enabled = personalization_mode != "none" if has_attribute?(:personalization_enabled)
        self.personalization_choices = [] unless %w[choices both].include?(personalization_mode) && has_attribute?(:personalization_choices)
        self.personalization_prompt = nil unless %w[text both].include?(personalization_mode) && has_attribute?(:personalization_prompt)
        self.personalization_prompt = personalization_prompt.to_s.squish.presence if has_attribute?(:personalization_prompt)
      end

      def personalization_is_known_and_complete
        return unless has_attribute?(:personalization_mode) && personalization_mode.present?

        unless PERSONALIZATIONS.include?(personalization_mode)
          errors.add(:personalization, "must be none, text, choices or both")
          return
        end
        return unless %w[choices both].include?(personalization_mode)

        lists = Array(personalization_choices)
        if lists.empty?
          errors.add(:personalization_choices, "need at least one list to pick from")
        elsif lists.size > MAX_CHOICE_LISTS
          errors.add(:personalization_choices, "can have at most #{MAX_CHOICE_LISTS} lists")
        else
          check_choice_lists(lists)
        end
      end

      # A list that says `@palette` (or `@palette:Woods`) stands for the shop's colors. Its values are looked up
      # when the buyer sees it, so a color added or switched off in the palette shows on every product at once.
      # The swatches are the color for each name, so the page can draw them.
      def with_palette(list, material = nil, joined: false)
        values = Array(list["values"])
        return list unless values.size == 1 && PaletteColor.token?(values.first)

        group, source = PaletteColor.token_parts(values.first)
        partners = source.nil? && joined ? joinable_materials(material) : []
        return with_joined_palette(list, group, [material, *partners]) if partners.any?

        source ||= material.presence
        token = "@palette#{":#{group}" if group}#{"/#{source}" if source}"
        colors = PaletteColor.for_token(token)
        expanded = list.merge("values" => colors.map(&:name),
                              "swatches" => colors.to_h { |color| [color.name, source ? color.shade_for(source) : color.hex] })
        special = source ? colors.select { |color| color.availability_in(source) == "special" }.map(&:name) : []
        special.any? ? expanded.merge("special" => special) : expanded
      end

      # The materials this product offers that join with the chosen one, as the owner set under "Materials that join".
      def joinable_materials(material)
        return [] if material.blank? || !defined?(MaterialJoin)

        MaterialJoin.partners(material).filter_map { |name| material_names.find { |offered| offered.casecmp?(name) } }
      end

      # The later parts of a piece (a trim, a top) may use any material that joins with the one chosen first, so the
      # list holds the colors of the chosen material and of its partners. A swatch is the shade from the first source
      # the color is mapped to, the chosen material first.
      def with_joined_palette(list, group, sources)
        colors = PaletteColor.for_token("@palette#{":#{group}" if group}").select { |color| sources.any? { |name| color.available_in?(name) } }
        source_of = ->(color) { sources.find { |name| color.available_in?(name) } }
        expanded = list.merge("values" => colors.map(&:name),
                              "swatches" => colors.to_h { |color| [color.name, color.shade_for(source_of.call(color))] })
        special = colors.select { |color| color.availability_in(source_of.call(color)) == "special" }.map(&:name)
        special.any? ? expanded.merge("special" => special) : expanded
      end

      MAX_MATERIALS = 8

      def materials_are_sensible
        return unless has_attribute?(:materials_offered)

        items = material_options
        errors.add(:materials_offered, "can list at most #{MAX_MATERIALS} materials") if items.size > MAX_MATERIALS
        errors.add(:materials_offered, "need a name of 40 letters or fewer") if items.any? { |item| item["name"].length > 40 }
        errors.add(:materials_offered, "can have a note of 300 letters or fewer") if items.any? { |item| item["note"].length > 300 }
      end

      def check_choice_lists(lists)
        names = lists.map { |list| list["name"].to_s.downcase }
        errors.add(:personalization_choices, "need a name on every list, before the colon") if names.any?(&:empty?)
        errors.add(:personalization_choices, "can't use the same list name twice") if names.uniq.size != names.size
        lists.each do |list|
          values = Array(list["values"])
          next if values.size == 1 && PaletteColor.token?(values.first)

          if values.size < 2
            errors.add(:personalization_choices, "#{list['name'].presence || 'A list'} needs at least two things to pick from")
          elsif values.size > MAX_CHOICE_VALUES
            errors.add(:personalization_choices, "#{list['name']} can have at most #{MAX_CHOICE_VALUES} things to pick from")
          end
        end
      end

      def lead_days_in_order
        return unless lead_time_columns? && lead_days_min && lead_days_max
        return if lead_days_max >= lead_days_min

        errors.add(:lead_days_max, "can't be less than the shortest time")
      end

      def supply_is_known_and_complete
        return unless @supply_requested

        if !SUPPLIES.include?(@supply_requested)
          errors.add(:supply, "must be stocked, supplier or made_to_order")
        elsif @supply_requested == "supplier" && supplier.to_s.strip.empty?
          errors.add(:supplier, "needs a name when you order this from a supplier")
        end
      end

      def tidy_seo_text
        %i[meta_title meta_description photo_alt].each do |column|
          self[column] = self[column].to_s.squish.presence if has_attribute?(column)
        end
      end
    end
  end
end
