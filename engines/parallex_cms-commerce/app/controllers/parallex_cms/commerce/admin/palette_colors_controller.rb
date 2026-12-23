# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class PaletteColorsController < ApplicationController
        include SimpleRecords

        private

        def model = PaletteColor
        def param_key = :palette_color
        def permitted = %i[name hex group_name position active]
        def list_path = admin_palette_colors_path
        def scope = PaletteColor.in_order.includes(:entries)
      end
    end
  end
end
