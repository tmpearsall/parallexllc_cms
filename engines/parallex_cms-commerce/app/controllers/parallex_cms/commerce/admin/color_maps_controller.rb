# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The owner's map of which colors come in which material, maker or supplier. Colors run down the side and
      # the places they come from run across the top. A tick means that color is sold in that one.
      class ColorMapsController < ApplicationController
        def show
          @colors = PaletteColor.in_order
          @sources = PaletteColor.sources
          extra = params[:add].to_s.squish
          @sources += [extra] if extra.present? && @sources.none? { |name| name.casecmp?(extra) }
        end

        def update
          PaletteColor.apply_map(params.fetch(:map, {}).to_unsafe_h, params[:sources])
          redirect_to admin_color_map_path, notice: "Saved."
        end
      end
    end
  end
end
