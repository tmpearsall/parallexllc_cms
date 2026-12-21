# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A box the shop ships in, with its packed weight, saved once and picked on each product.
    class PackageProfile < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      has_many :products, dependent: :nullify

      validates :name, presence: true, uniqueness: { case_sensitive: false }
      validates :length_in, :width_in, :height_in, :weight_oz,
                numericality: { greater_than: 0, allow_nil: true }

      def dimensions_text
        parts = [length_in, width_in, height_in]
        parts.all? ? parts.map { |n| format("%g", n) }.join(" x ") + " in" : nil
      end

      def label
        [name, dimensions_text, (weight_oz && "#{format('%g', weight_oz)} oz")].compact.join(", ")
      end
    end
  end
end
