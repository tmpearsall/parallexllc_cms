# frozen_string_literal: true

module ParallexCms
  module Commerce
    class CheckoutsController < ApplicationController
      def create
        if current_cart.blank? || current_cart.cart_items.none?
          redirect_to cart_path, alert: "Your cart is empty." and return
        end

        if Cart.contact_columns? && !current_cart.save_email(params[:email])
          redirect_to cart_path, alert: "Enter a valid email address so we can send your receipt." and return
        end

        pricing = nil
        if Cart.address_mode?
          pricing = Pricing.new(current_cart, country: current_cart.ship_country, state: current_cart.ship_state,
                                              rate_id: current_cart.shipping_rate_id, coupon_code: current_cart.coupon_code).call
          problem = address_problem(pricing)
          redirect_to(cart_path, alert: problem) and return if problem

          # What the buyer was shown, kept so the order records exactly this.
          current_cart.update!(shipping_cents: pricing.shipping_cents, tax_cents: pricing.tax_cents,
                               discount_cents: pricing.discount_cents, shipping_method: pricing.shipping_label,
                               coupon_code: pricing.coupon&.code)
        end

        session = StripeCheckoutSession.new(
          current_cart,
          success_url: checkout_success_url(session_id: "{CHECKOUT_SESSION_ID}"),
          cancel_url: cart_url,
          pricing: pricing
        ).create

        redirect_to session.url, allow_other_host: true
      end

      # A plain sentence about what is missing before the buyer can pay, or nil.
      def address_problem(pricing)
        return "Enter where this is going, then choose Update total." unless current_cart.address?
        return "Sorry, we can't ship to that address yet. Please call us." if pricing.unshippable
        return "Choose a shipping method, then choose Update total." if pricing.needs_shipping && ShippingZone.configured? && pricing.shipping_rate.nil?
        return "Your order is free, so please call us to place it." if pricing.total_cents <= 0

        nil
      end

      def success
        @stripe_session_id = params[:session_id]
        order = Order.find_by(stripe_checkout_session_id: @stripe_session_id) if @stripe_session_id.present?
        @download_token = order.download_token if order&.receipt_available? && order.digital_products.any?
      end
    end
  end
end
