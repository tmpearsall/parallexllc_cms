# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Rates belong to a zone and are edited on the zone's page.
      class ShippingRatesController < ApplicationController
        before_action :set_zone

        def create
          rate = @zone.rates.new(rate_params)
          if rate.save
            redirect_to edit_admin_shipping_zone_path(@zone), notice: "Rate added."
          else
            redirect_to edit_admin_shipping_zone_path(@zone), alert: rate.errors.full_messages.to_sentence
          end
        end

        def update
          rate = @zone.rates.find(params[:id])
          if rate.update(rate_params)
            redirect_to edit_admin_shipping_zone_path(@zone), notice: "Rate saved."
          else
            redirect_to edit_admin_shipping_zone_path(@zone), alert: rate.errors.full_messages.to_sentence
          end
        end

        def destroy
          @zone.rates.find(params[:id]).destroy
          redirect_to edit_admin_shipping_zone_path(@zone), notice: "Rate removed."
        end

        private

        def set_zone
          @zone = ShippingZone.find(params[:shipping_zone_id])
        end

        def rate_params
          params.require(:shipping_rate).permit(:name, :amount_dollars, :min_weight_oz, :max_weight_oz, :min_subtotal_dollars,
                                                :max_subtotal_dollars, :free_over_dollars, :active)
        end
      end
    end
  end
end
