# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class CheckoutsController < ApplicationController
      def create
        if current_cart.blank? || current_cart.cart_items.none?
          redirect_to cart_path, alert: "Your cart is empty." and return
        end

        if Cart.contact_columns? && !current_cart.save_email(params[:email])
          redirect_to cart_path, alert: "Enter a valid email address so we can send your receipt." and return
        end

        session = StripeCheckoutSession.new(
          current_cart,
          success_url: checkout_success_url(session_id: "{CHECKOUT_SESSION_ID}"),
          cancel_url: cart_url
        ).create

        redirect_to session.url, allow_other_host: true
      end

      def success
        @stripe_session_id = params[:session_id]
      end
    end
  end
end
