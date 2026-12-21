# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class CouponsController < ApplicationController
        self.area = :support

        include SimpleRecords

        private

        def model = Coupon
        def param_key = :coupon
        def permitted = %i[code kind amount_text free_shipping min_subtotal_dollars starts_at ends_at max_uses active]
        def list_path = admin_coupons_path
      end
    end
  end
end
