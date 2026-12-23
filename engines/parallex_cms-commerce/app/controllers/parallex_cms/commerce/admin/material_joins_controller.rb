# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The owner's list of materials that can be joined in one piece, such as Wood with PLA. Lives on the Color map page.
      class MaterialJoinsController < ApplicationController
        before_action :require_table

        def create
          join = MaterialJoin.new(params.fetch(:material_join, {}).permit(:source, :joins_with))
          if join.save
            redirect_to admin_color_map_path, notice: "Saved: #{join}."
          else
            redirect_to admin_color_map_path, alert: join.errors.full_messages.to_sentence
          end
        end

        def destroy
          MaterialJoin.find(params[:id]).destroy!
          redirect_to admin_color_map_path, notice: "Removed."
        end

        private

        def require_table
          return if MaterialJoin.table_exists?

          redirect_to admin_color_map_path, alert: "This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade and then bin/rails db:migrate."
        end
      end
    end
  end
end
