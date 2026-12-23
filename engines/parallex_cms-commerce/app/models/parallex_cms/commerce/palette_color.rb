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
      # "@palette" or "@palette:Woods"
      TOKEN = /\A@palette(?::(.+))?\z/i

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

        group = TOKEN.match(token.to_s.strip)&.captures&.first&.squish.presence
        colors = active.in_order.to_a
        group ? colors.select { |color| color.group_name.casecmp?(group) } : colors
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
