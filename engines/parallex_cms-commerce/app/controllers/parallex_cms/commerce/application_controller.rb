# frozen_string_literal: true

module ParallexCms
  module Commerce
    class ApplicationController < ActionController::Base
      # Isolated engine controllers do NOT automatically inherit the host app's
      # layouts/application -- verified empirically (see parallex_cms-booking and
      # parallex_cms-try_on, which both hit this). Declared explicitly here from the
      # start rather than rediscovering it a third time.
      layout "application"
      protect_from_forgery with: :exception

      helper_method :current_cart, :customer_accounts?, :signed_in_customer

      private

      # True when this shop has shopper accounts set up (Devise with a :customer mapping).
      def customer_accounts?
        defined?(::Devise) && ::Devise.mappings.key?(:customer)
      end

      def signed_in_customer
        current_customer if customer_accounts?
      end

      def current_cart
        @current_cart ||= session[:parallex_cms_commerce_cart_id].then { |id| id && Cart.open.find_by(id: id) }
      end

      def current_cart!
        current_cart || begin
          cart = Cart.create!
          session[:parallex_cms_commerce_cart_id] = cart.id
          @current_cart = cart
        end
      end
    end
  end
end
