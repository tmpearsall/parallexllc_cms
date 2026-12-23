# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Load products from a spreadsheet saved as CSV. Shows what would happen first, then saves only when
      # the owner says so. Behind the auth engine's login.
      class CatalogImportsController < ApplicationController
        self.area = :catalog

        MAX_BYTES = 2_000_000

        def new; end

        def template
          send_data CatalogImport.template_csv, filename: "catalog-template.csv", type: "text/csv"
        end

        def preview
          @text = uploaded_text
          return render(:new, status: :unprocessable_entity) if @text.nil?

          # A sheet from Shopify or WooCommerce is turned into ours first, and the owner is told.
          converted = Importers.convert(@text)
          @text = converted.text
          @source = converted.source
          @notes = converted.notes

          @update_existing = params[:update_existing] == "1"
          @result = CatalogImport.new(@text, update_existing: @update_existing).preview
        end

        def create
          @text = params[:csv_text].to_s
          update_existing = params[:update_existing] == "1"
          importer = CatalogImport.new(@text, update_existing: update_existing)
          result = importer.apply!
          if result.is_a?(CatalogImport::Result)
            redirect_to new_admin_catalog_import_path, alert: result.fatal
          else
            problems = importer.photo_problems.map { |name, link, why| "#{name}: #{link.truncate(60)} #{why}" }
            redirect_to admin_products_path, notice: "Loaded: #{result[:create]} new, #{result[:update]} updated. Add photos on each product that has none.",
                                             alert: problems.presence && "Some photos did not load: #{problems.join('; ')}"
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
