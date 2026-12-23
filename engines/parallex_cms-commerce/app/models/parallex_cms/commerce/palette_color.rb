# frozen_string_literal: true

module ParallexCms
  module Commerce
    # One color the shop offers, such as "Navy" or "Walnut". A product's list of things to pick from can say
    # `@palette` (every color in use) or `@palette:Woods` (just that group) instead of naming each color, so a
    # color is added, renamed or switched off in one place.
    class PaletteColor < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      DEFAULT_GROUP = "Colors"
      HEX = /\A#\h{6}\z/
      # "@palette", "@palette:Woods", "@palette/PETG" or "@palette:Woods/PLA": the group and the material are both optional.
      TOKEN = %r{\A@palette(?::([^/]+))?(?:/(.+))?\z}i

      validates :name, presence: true, length: { maximum: 60 }, uniqueness: { case_sensitive: false }
      validates :hex, format: { with: HEX, message: "must be a color such as #1f6bff" }
      validates :position, numericality: { only_integer: true }

      before_validation :tidy

      scope :active, -> { where(active: true) }
      scope :in_order, -> { order(:position, :id) }

      # Every material, brand or supplier the shop has mapped colors to, in the order first seen.
      def self.sources
        return [] unless table_exists? && column_names.include?("materials")

        in_order.flat_map(&:materials_list).uniq { |name| name.downcase }
      end

      # Saves the owner's color map. `map` is { color id => [the sources ticked] }, and `sources` is every column that was
      # shown, so a source is only ever set or cleared when its column was on the screen.
      def self.apply_map(map, sources)
        shown = Array(sources).map { |name| name.to_s.squish }.reject(&:empty?)
        find_each do |color|
          ticked = Array(map[color.id.to_s]).map { |name| name.to_s.squish }
          color.update!(materials: shown.select { |name| ticked.any? { |t| t.casecmp?(name) } }.join(", "))
        end
      end

      def self.token?(value)
        TOKEN.match?(value.to_s.strip)
      end

      # The colors a token stands for, in the order the shop set. Empty when the shop has no palette yet.
      def self.for_token(token)
        return [] unless table_exists?

        group, material = TOKEN.match(token.to_s.strip)&.captures&.map { |part| part&.squish.presence }
        colors = active.in_order.to_a
        colors = colors.select { |color| color.group_name.casecmp?(group) } if group
        colors = colors.select { |color| color.available_in?(material) } if material
        colors
      end

      # Where this color comes in: ["PLA", "PETG"], or ["Gabor", "Envy"]. The shop chooses the words (a material, a maker,
      # a supplier). Empty means nothing has been mapped yet, and the color is left out of any list filtered to one of them.
      def materials_list
        has_attribute?(:materials) ? materials.to_s.split(/[,|;]/).map(&:squish).reject(&:empty?).uniq : []
      end

      def available_in?(material)
        materials_list.any? { |known| known.casecmp?(material.to_s.squish) }
      end

      private

      def tidy
        self.name = name.to_s.squish
        self.group_name = group_name.to_s.squish.presence || DEFAULT_GROUP
        text = hex.to_s.strip.downcase
        text = "##{text}" if text.match?(/\A\h{6}\z/)
        self.hex = text
        self.materials = materials_list.join(", ").presence if has_attribute?(:materials)
      end
    end
  end
end
