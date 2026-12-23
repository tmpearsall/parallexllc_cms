# frozen_string_literal: true

module ParallexCms
  module Commerce
    class CheckoutsController < ApplicationController
      # Pay by card (Stripe's page), or with PayPal when the cart's PayPal button was the one pressed. Both
      # buttons are in one form, so they share one address and one security token.
      def create
        return start_paypal if params[:provider] == "paypal"

        pricing = prepare_checkout
        return if performed?

        session = StripeCheckoutSession.new(
          current_cart,
          success_url: checkout_success_url(session_id: "{CHECKOUT_SESSION_ID}"),
          cancel_url: cart_url,
          pricing: pricing
        ).create

        redirect_to session.url, allow_other_host: true
      end

      # PayPal sends the buyer here with ?token=<PayPal's order id> once the payment is approved.
      def paypal_return
        outcome = OrderFromPaypal.new(params[:token]).call
        if outcome.order
          redirect_to checkout_success_path(session_id: outcome.order.stripe_checkout_session_id)
        else
          redirect_to cart_path, alert: outcome.error
        end
      end

      def success
        @stripe_session_id = params[:session_id]
        order = Order.find_by(stripe_checkout_session_id: @stripe_session_id) if @stripe_session_id.present?
        @download_token = order.download_token if order&.receipt_available? && order.digital_products.any?
      end

      private

      # Pay with PayPal: the buyer approves the payment on PayPal's page, then comes back to paypal_return.
      def start_paypal
        return redirect_to(cart_path, alert: "PayPal is not set up for this shop.") unless PaypalClient.configured?

        prepare_checkout
        return if performed?

        checkout = PaypalCheckout.new(current_cart, return_url: paypal_return_url, cancel_url: cart_url).create
        redirect_to checkout.approve_url, allow_other_host: true
      rescue PaypalClient::Error => e
        Rails.logger&.error("[parallex_cms commerce] PayPal could not start: #{e.message}")
        redirect_to cart_path, alert: "PayPal could not start the payment. Please try again, or pay by card."
      end

      # What both ways of paying need first: something in the cart, an email for the receipt, and (for a
      # shop that prices shipping and tax) an address and what the buyer was shown. Redirects, and so
      # leaves `performed?` true, when something is missing. Returns the Pricing, or nil with no address step.
      def prepare_checkout
        if current_cart.blank? || current_cart.cart_items.none?
          redirect_to cart_path, alert: "Your cart is empty." and return
        end

        if !ShopSetting.shipping_decided? && current_cart.physical_items?
          redirect_to cart_path, alert: "Shipping is not set up for this shop yet, so we cannot take this order online. Please call us and we will help." and return
        end

        if Cart.contact_columns? && !current_cart.save_email(params[:email])
          redirect_to cart_path, alert: "Enter a valid email address so we can send your receipt." and return
        end

        return unless Cart.address_mode?

        pricing = Pricing.new(current_cart, country: current_cart.ship_country, state: current_cart.ship_state,
                                            rate_id: current_cart.shipping_rate_id, coupon_code: current_cart.coupon_code).call
        problem = address_problem(pricing)
        redirect_to(cart_path, alert: problem) and return if problem

        # What the buyer was shown, kept so the order records exactly this.
        current_cart.update!(shipping_cents: pricing.shipping_cents, tax_cents: pricing.tax_cents,
                             discount_cents: pricing.discount_cents, shipping_method: pricing.shipping_label,
                             coupon_code: pricing.coupon&.code)
        pricing
      end

      # A plain sentence about what is missing before the buyer can pay, or nil.
      def address_problem(pricing)
        return "Enter where this is going, then choose Update total." unless current_cart.address?
        return "Sorry, we can't ship to that address yet. Please call us." if pricing.unshippable
        return "Choose a shipping method, then choose Update total." if pricing.needs_shipping && ShippingZone.configured? && pricing.shipping_rate.nil?
        return "Your order is free, so please call us to place it." if pricing.total_cents <= 0

        nil
      end
    end
  end
end
