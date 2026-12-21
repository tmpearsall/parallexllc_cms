# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      class RedirectsController < ApplicationController
        before_action :set_redirect, only: %i[edit update destroy]

        def index
          @redirects = Redirect.order(:from_path)
        end

        def new
          @redirect = Redirect.new
        end

        def create
          @redirect = Redirect.new(redirect_params)
          if @redirect.save
            redirect_to admin_redirects_path, notice: "Saved. Visitors to the old address now go to the new one."
          else
            render :new, status: :unprocessable_entity
          end
        end

        def edit; end

        def update
          if @redirect.update(redirect_params)
            redirect_to admin_redirects_path, notice: "Saved."
          else
            render :edit, status: :unprocessable_entity
          end
        end

        def destroy
          @redirect.destroy
          redirect_to admin_redirects_path, notice: "Removed. The old address will show a 'not found' page again."
        end

        private

        def set_redirect
          @redirect = Redirect.find(params[:id])
        end

        def redirect_params
          params.require(:redirect).permit(:from_path, :to_path)
        end
      end
    end
  end
end
