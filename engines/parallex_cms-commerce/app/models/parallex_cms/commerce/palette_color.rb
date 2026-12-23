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

      # The materials this color comes in: ["PLA", "PETG"]. Empty means it comes in every material.
      def materials_list
        has_attribute?(:materials) ? materials.to_s.split(/[,|;]/).map(&:squish).reject(&:empty?).uniq : []
      end

      def available_in?(material)
        list = materials_list
        list.empty? || list.any? { |known| known.casecmp?(material.to_s.squish) }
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
