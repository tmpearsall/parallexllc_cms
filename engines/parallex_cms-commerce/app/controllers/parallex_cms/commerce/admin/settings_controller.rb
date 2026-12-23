# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The few settings the shop owner can change without a developer. Sits behind the auth engine's login.
      class SettingsController < ApplicationController
        before_action :require_table
        before_action :set_setting

        def show; end

        def update
          if @setting.update(setting_params)
            redirect_to admin_settings_path, notice: "Saved."
          else
            render :show, status: :unprocessable_entity
          end
        end

        # Sends one email to the saved address, so the owner can see that mail works before it matters.
        def test_email
          to = ShopSetting.owner_email
          if to.blank?
            redirect_to admin_settings_path, alert: "Save an email address first, then send the test."
          elsif !MailSetup.configured? || MailSetup.from_address.blank?
            redirect_to admin_settings_path, alert: "This site cannot send email yet. See the note on this page."
          else
            begin
              OwnerMailer.test_message(to).deliver_now
              redirect_to admin_settings_path, notice: "Test email sent to #{to}. It can take a minute to arrive."
            rescue StandardError => e
              Rails.logger&.error("[parallex_cms commerce] test email failed: #{e.class}: #{e.message}")
              redirect_to admin_settings_path, alert: "The test email could not be sent (#{e.class}). Check the mail settings."
            end
          end
        end

        private

        # A shop installed before settings existed has no table for them until it upgrades.
        def require_table
          return if ShopSetting.table_exists?

          render html: helpers.tag.main(class: "shop-admin") {
            helpers.safe_join([
              helpers.tag.h1("Settings"),
              helpers.tag.p("This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade " \
                            "and then bin/rails db:migrate.")
            ])
          }, layout: true
        end

        def set_setting
          @setting = ShopSetting.current
        end

        def setting_params
          params.fetch(:shop_setting, {}).permit(*[:owner_email, :shop_name, *(%i[shop_address shop_phone receipt_note material_label quote_phone_required quote_max_colors quote_prompt variant_label lead_time_unit] & ShopSetting.column_names.map(&:to_sym))])
        end
      end
    end
  end
end
