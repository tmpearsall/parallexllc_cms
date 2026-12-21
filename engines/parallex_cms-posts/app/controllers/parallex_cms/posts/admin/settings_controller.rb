# frozen_string_literal: true

module ParallexCms
  module Posts
    module Admin
      class SettingsController < ApplicationController
        def show
          @setting = Setting.current
          @ai_ready = AiClient.available?
        end

        def update
          @setting = Setting.current
          if @setting.update(params.require(:setting).permit(:reminder_days, :voice_notes))
            redirect_to admin_settings_path, notice: "Saved."
          else
            @ai_ready = AiClient.available?
            render :show, status: :unprocessable_entity
          end
        end
      end
    end
  end
end
