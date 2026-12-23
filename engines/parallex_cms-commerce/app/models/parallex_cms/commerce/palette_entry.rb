# frozen_string_literal: true

module ParallexCms
  module Commerce
    # One place a color comes from, and how: "Navy" in "PETG", on the shelf, in the shade PETG's navy really is.
    # The place is the shop's own word (a material, a maker, a supplier). No entry means the color does not come in it.
    class PaletteEntry < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      # stock: on the shelf. special: ordered in for the job, so it takes longer.
      AVAILABILITIES = %w[stock special].freeze

      belongs_to :palette_color, class_name: "ParallexCms::Commerce::PaletteColor", inverse_of: :entries

      validates :source, presence: true, length: { maximum: 60 }
      validates :source, uniqueness: { scope: :palette_color_id, case_sensitive: false }
      validates :availability, inclusion: { in: AVAILABILITIES }
      validates :hex, format: { with: PaletteColor::HEX, message: "must be a color such as #1f6bff" }, allow_nil: true

      before_validation :tidy

      # Every place any color has been mapped to, once each, in the order first used.
      def self.sources
        return [] unless table_exists?

        order(:id).pluck(:source).uniq(&:downcase)
      end

      def special?
        availability == "special"
      end

      private

      def tidy
        self.source = source.to_s.squish
        text = hex.to_s.strip.downcase
        text = "##{text}" if text.match?(/\A\h{6}\z/)
        self.hex = text.presence
      end
    end
  end
end
