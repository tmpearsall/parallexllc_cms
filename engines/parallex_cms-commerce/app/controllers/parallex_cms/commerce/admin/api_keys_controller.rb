# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Keys for outside services. Super admin only (the default for a screen with no area).
      class ApiKeysController < ApplicationController
        def index
          @keys = ApiKey.order(:id)
        end

        def new
          @key = ApiKey.new
        end

        def create
          @key = ApiKey.new(name: params.dig(:api_key, :name), can_write: params.dig(:api_key, :can_write) == "1")
          if @key.save
            render :created # the only time the key is shown
          else
            render :new, status: :unprocessable_entity
          end
        end

        def destroy
          ApiKey.find(params[:id]).revoke!
          redirect_to admin_api_keys_path, notice: "That key no longer works."
        end
      end
    end
  end
end
