# frozen_string_literal: true

require "securerandom"

module ParallexCms
  module Commerce
    # Starts a PayPal payment for a cart. The buyer is sent to PayPal to approve it, then comes back to
    # the shop, where OrderFromPaypal takes (or holds) the money and makes the order.
    class PaypalCheckout
      Result = Struct.new(:paypal_order_id, :approve_url)

      # What the buyer pays, in cents: the items, less any discount, plus shipping and tax. When the cart
      # has no address yet, the shipping, tax and discount are all nil and it is just the items.
      def self.amount_cents(cart)
        return cart.total_cents unless Cart.address_mode?

        cart.total_cents + cart.shipping_cents.to_i + cart.tax_cents.to_i - cart.discount_cents.to_i
      end

      def initialize(cart, return_url:, cancel_url:, client: PaypalClient.new)
        @cart = cart
        @return_url = return_url
        @cancel_url = cancel_url
        @client = client
      end

      def create
        amount = self.class.amount_cents(@cart)
        raise PaypalClient::Error, "There is nothing to pay for." unless amount.positive?

        order = @client.create_order(body(amount))
        link = Array(order["links"]).find { |l| %w[payer-action approve].include?(l["rel"]) }
        raise PaypalClient::Error, "PayPal did not say where to send the buyer." unless link && order["id"]

        Result.new(order["id"], link["href"])
      end

      private

      # Money is only held (not taken) when something has to be ordered from a supplier first.
      def intent
        @cart.needs_hold? ? "AUTHORIZE" : "CAPTURE"
      end

      def body(amount)
        {
          intent: intent,
          purchase_units: [{
            reference_id: "cart-#{@cart.id}",
            custom_id: @cart.id.to_s,
            description: description,
            amount: { currency_code: PaypalClient::CURRENCY, value: PaypalClient.money(amount) }
          }],
          payment_source: { paypal: { experience_context: {
            return_url: @return_url, cancel_url: @cancel_url, user_action: "PAY_NOW", shipping_preference: shipping_preference
          } } }
        }
      end

      # The shop's own cart already holds the address when there is one. Otherwise PayPal asks for it.
      def shipping_preference
        return "NO_SHIPPING" if @cart.try(:ship_line1).present? || !@cart.physical_items?

        "GET_FROM_FILE"
      end

      def description
        names = @cart.cart_items.includes(variant: :product).map { |item| item.variant.product.name }.uniq
        names.join(", ").truncate(120)
      end
    end
  end
end
