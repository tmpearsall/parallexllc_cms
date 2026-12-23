# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Load the shop's colors and color map from a spreadsheet saved as CSV, or take the current ones out as a
      # sheet to edit. Shows what would happen first, then saves only when the owner says so.
      class PaletteImportsController < ApplicationController
        self.area = :catalog

        MAX_BYTES = 1_000_000

        def new; end

        def export
          send_data PaletteImport.export_csv, filename: "colors.csv", type: "text/csv"
        end

        def sample
          send_data PaletteImport.sample_csv, filename: "colors-sample.csv", type: "text/csv"
        end

        def preview
          @text = uploaded_text
          return render(:new, status: :unprocessable_entity) if @text.nil?

          @result = PaletteImport.new(@text).preview
        end

        def create
          result = PaletteImport.new(params[:csv_text].to_s).apply!
          if result.is_a?(PaletteImport::Result)
            redirect_to new_admin_palette_import_path, alert: result.fatal
          else
            redirect_to admin_color_map_path,
                        notice: "Loaded: #{result[:create]} new colors, #{result[:update]} updated, #{result[:boxes]} map boxes changed."
          end
        end

        private

        def uploaded_text
          file = params[:file]
          text = file.respond_to?(:read) ? file.read(MAX_BYTES + 1).to_s : params[:csv_text].to_s
          if text.bytesize > MAX_BYTES
            flash.now[:alert] = "That file is too large."
            return nil
          end
          if text.strip.empty?
            flash.now[:alert] = "Choose a CSV file first."
            return nil
          end
          text.dup.force_encoding("UTF-8").scrub
        end
      end
    end
  end
end
