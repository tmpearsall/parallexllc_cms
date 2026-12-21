# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      class SettingsController < ApplicationController
        before_action { @setting = Setting.current }

        def show; end

        def update
          if params[:new_link]
            @setting.new_preview_token!
            redirect_to admin_settings_path, notice: "New private link made. The old one no longer works."
          elsif @setting.update(params.require(:setting).permit(:coming_soon, :headline, :message))
            redirect_to admin_settings_path, notice: @setting.coming_soon ? "Saved. Visitors now see the coming-soon page." : "Saved. The site is open to everyone."
          else
            render :show, status: :unprocessable_entity
          end
        end
      end
    end
  end
end
