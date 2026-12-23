# frozen_string_literal: true

module ParallexCms
  module Commerce
    # One color the shop offers, such as "Navy" or "Walnut". A product's list of things to pick from can say
    # `@palette` (every color in use) or `@palette:Woods` (just that group) instead of naming each color, so a
    # color is added, renamed or switched off in one place. `@palette/PETG` or `@palette/Gabor` keeps only the
    # colors the shop has mapped to that material, maker or supplier.
    class PaletteColor < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      DEFAULT_GROUP = "Colors"
      HEX = /\A#\h{6}\z/
      # "@palette", "@palette:Woods", "@palette/PETG" or "@palette:Woods/PLA": the group and the source are both optional.
      TOKEN = %r{\A@palette(?::([^/]+))?(?:/(.+))?\z}i

      has_many :entries, class_name: "ParallexCms::Commerce::PaletteEntry", foreign_key: :palette_color_id,
                         dependent: :destroy, inverse_of: :palette_color

      validates :name, presence: true, length: { maximum: 60 }, uniqueness: { case_sensitive: false }
      validates :hex, format: { with: HEX, message: "must be a color such as #1f6bff" }
      validates :position, numericality: { only_integer: true }

      before_validation :tidy

      scope :active, -> { where(active: true) }
      scope :in_order, -> { order(:position, :id) }

      def self.token?(value)
        TOKEN.match?(value.to_s.strip)
      end

      # [group, source] from a token, each nil when the token does not name one.
      def self.token_parts(token)
        TOKEN.match(token.to_s.strip)&.captures&.map { |part| part&.squish.presence } || [nil, nil]
      end

      # The colors a token stands for, in the order the shop set. Empty when the shop has no palette yet.
      def self.for_token(token)
        return [] unless table_exists?

        group, source = token_parts(token)
        colors = active.in_order.includes(:entries).to_a
        colors = colors.select { |color| color.group_name.casecmp?(group) } if group
        colors = colors.select { |color| color.available_in?(source) } if source
        colors
      end

      # Every material, maker or supplier the shop has mapped colors to, in the order first used.
      def self.sources
        PaletteEntry.sources
      end

      # Saves the owner's color map. `cells` is { color id => { column number => { "state" => "stock", "hex" => "#..." } } },
      # `sources` the column names in the order they were shown. A blank state removes the color from that column.
      # Returns a plain sentence for each shade that could not be saved.
      def self.apply_map(cells, sources)
        names = Array(sources).map { |name| name.to_s.squish }
        problems = []
        includes(:entries).find_each do |color|
          row = cells[color.id.to_s] || {}
          names.each_with_index do |source, index|
            next if source.empty?

            cell = row[index.to_s] || {}
            state = cell["state"].to_s
            if PaletteEntry::AVAILABILITIES.include?(state)
              problem = color.set_source(source, state, cell["hex"])
              problems << "#{color.name} in #{source}: #{problem}" if problem
            else
              color.clear_source(source)
            end
          end
        end
        problems
      end

      def entry_for(source)
        wanted = source.to_s.squish
        entries.to_a.find { |entry| entry.source.casecmp?(wanted) }
      end

      def available_in?(source)
        !entry_for(source).nil?
      end

      # "stock", "special" or nil when the color does not come in that source.
      def availability_in(source)
        entry_for(source)&.availability
      end

      # The shade this color really is from that source. The color's own shade when none was set.
      def shade_for(source)
        entry_for(source)&.hex || hex
      end

      # The places this color comes in: ["PLA", "PETG"].
      def sources_list
        entries.map(&:source)
      end

      # Marks the color as coming in a source. Returns nil when saved, or a sentence about what was wrong.
      def set_source(source, availability = "stock", shade = nil)
        entry = entry_for(source) || entries.build(source: source)
        entry.availability = availability
        entry.hex = shade
        return nil if entry.save

        entries.delete(entry) if entry.new_record?
        entry.errors.full_messages.to_sentence
      end

      def clear_source(source)
        entry = entry_for(source)
        entry&.destroy
        entries.reset
      end

      private

      def tidy
        self.name = name.to_s.squish
        self.group_name = group_name.to_s.squish.presence || DEFAULT_GROUP
        text = hex.to_s.strip.downcase
        text = "##{text}" if text.match?(/\A\h{6}\z/)
        self.hex = text
      end
    end
  end
end
