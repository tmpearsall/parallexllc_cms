# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class ShippingZonesController < ApplicationController
        include SimpleRecords

        # "We ship everything free" (no shipping charge): the owner's answer when there are no zones.
        def free
          setting = ShopSetting.order(:id).first || ShopSetting.new
          unless setting.has_attribute?(:free_shipping_ok)
            return redirect_to(list_path, alert: "This shop needs an upgrade first. Run bin/rails generate parallex_cms:commerce:upgrade and then bin/rails db:migrate.")
          end

          setting.free_shipping_ok = params[:free_shipping_ok] == "1"
          if setting.save
            redirect_to list_path, notice: "Saved."
          else
            redirect_to list_path, alert: setting.errors.full_messages.to_sentence
          end
        end

        private

        def model = ShippingZone
        def param_key = :shipping_zone
        def permitted = %i[name countries_text states_text position active]
        def list_path = admin_shipping_zones_path

        def scope = ShippingZone.order(:position, :id).includes(:rates)
      end
    end
  end
end
