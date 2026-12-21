# frozen_string_literal: true

require "securerandom"
require_relative "order_lines"

module ParallexCms
  module Commerce
    # An order the owner takes by phone and has already been paid some way other than Stripe (cash, a
    # check, a card on her own reader). It becomes a normal paid order in the same list as web orders.
    class ManualOrder
      PAYMENT_METHODS = ["Cash", "Check", "Card (my own reader)", "Other"].freeze

      def initialize(cart, details, payment_method)
        @cart = cart
        @details = details
        @payment_method = PAYMENT_METHODS.include?(payment_method) ? payment_method : "Other"
      end

      def call
        ActiveRecord::Base.transaction do
          order = Order.create!(attributes.slice(*Order.column_names.map(&:to_sym)))
          @cart.cart_items.includes(variant: :product).each do |item|
            order.order_items.create!(OrderLines.attributes_for(item))
            OrderLines.take_from_stock(item)
          end
          @cart.update!(status: :converted)
          order
        end
      end

      private

      def attributes
        {
          customer_email: @details[:customer_email].to_s.strip,
          customer_name: @details[:customer_name].to_s.strip.presence,
          customer_phone: @details[:customer_phone].to_s.strip.presence,
          stripe_checkout_session_id: "phone-#{SecureRandom.hex(8)}",
          total_cents: @cart.total_cents,
          status: :paid,
          source: "phone",
          payment_method: @payment_method,
          paid_at: Time.current,
          shipping_name: @details[:shipping_name].to_s.strip.presence || @details[:customer_name].to_s.strip.presence,
          shipping_line1: @details[:shipping_line1].to_s.strip.presence,
          shipping_line2: @details[:shipping_line2].to_s.strip.presence,
          shipping_city: @details[:shipping_city].to_s.strip.presence,
          shipping_state: @details[:shipping_state].to_s.strip.presence,
          shipping_postal_code: @details[:shipping_postal_code].to_s.strip.presence,
          shipping_country: @details[:shipping_country].to_s.strip.presence || "US"
        }
      end
    end
  end
end
