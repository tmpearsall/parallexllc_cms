# frozen_string_literal: true

module ParallexCms
  module Commerce
    class CartsController < ApplicationController
      def show
        @cart = current_cart
        @pricing = pricing_for(@cart) if @cart
      end

      # "Update total": keeps the address, the shipping choice and the coupon, then shows the new price.
      def update
        cart = current_cart
        redirect_to(cart_path, alert: "Your cart is empty.") and return unless cart

        cart.update!(cart_params)
        cart.save_email(params[:email]) if params[:email].present? && Cart.contact_columns?
        @pricing = pricing_for(cart)
        # A coupon that can't be used is dropped, so it can't ride along into checkout.
        cart.update!(coupon_code: nil) if @pricing.coupon_problem
        flash[:alert] = @pricing.coupon_problem if @pricing.coupon_problem
        redirect_to cart_path
      end

      private

      def cart_params
        return {} unless Cart.address_mode? || params.key?(:coupon_code)

        permitted = params.permit(*Cart::ADDRESS_FIELDS, :shipping_rate_id, :coupon_code)
        permitted[:coupon_code] = Coupon.normalize(permitted[:coupon_code]).presence if permitted.key?(:coupon_code)
        values = permitted.to_h.transform_values { |value| value.is_a?(String) ? value.strip : value }
        %w[ship_state ship_country].each { |key| values[key] = values[key].upcase if values[key] }
        values
      end

      def pricing_for(cart)
        Pricing.new(cart, country: cart.try(:ship_country), state: cart.try(:ship_state),
                          rate_id: cart.try(:shipping_rate_id), coupon_code: cart.try(:coupon_code)).call
      end
    end
  end
end
