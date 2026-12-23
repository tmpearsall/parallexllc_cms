# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The owner's map of which colors come in which material, maker or supplier. Colors run down the side and
      # the places they come from run across the top. Each box says whether that color is on the shelf, is a
      # special order, or is not offered there, and can carry the shade it really is from that source.
      class ColorMapsController < ApplicationController
        def show
          @colors = PaletteColor.in_order.includes(:entries)
          @sources = PaletteColor.sources
          @joins = MaterialJoin.table_exists? ? MaterialJoin.order(:id).to_a : nil
          extra = params[:add].to_s.squish
          @sources += [extra] if extra.present? && @sources.none? { |name| name.casecmp?(extra) }
        end

        def update
          problems = PaletteColor.apply_map(params.fetch(:map, {}).to_unsafe_h, params[:sources])
          if problems.empty?
            redirect_to admin_color_map_path, notice: "Saved."
          else
            redirect_to admin_color_map_path, alert: "Saved, except: #{problems.join('; ')}."
          end
        end
      end
    end
  end
end
