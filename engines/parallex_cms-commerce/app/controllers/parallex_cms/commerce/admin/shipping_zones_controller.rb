# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class ShippingZonesController < ApplicationController
        include SimpleRecords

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
