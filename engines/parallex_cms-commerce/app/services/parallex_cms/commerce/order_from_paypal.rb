# frozen_string_literal: true

require_relative "order_from_checkout_session"

module ParallexCms
  module Commerce
    # The buyer has come back from PayPal. This takes the money (or holds it, when something has to be
    # ordered from a supplier) and makes the order, with the same lines, stock, coupon and email as a card
    # order. Safe to run twice for one PayPal payment: it finds the order it already made.
    class OrderFromPaypal
      Outcome = Struct.new(:order, :error)

      # PayPal's order, shaped like the Stripe session OrderFromCheckoutSession already knows how to read.
      Customer = Struct.new(:email, :name)
      Session = Struct.new(:id, :metadata, :customer_details, :customer_email, :amount_total, :payment_intent, :shipping_details) do
        def [](key)
          to_h[key.to_sym]
        end
      end

      def initialize(paypal_order_id, client: PaypalClient.new)
        @paypal_id = paypal_order_id.to_s
        @client = client
      end

      def call
        return Outcome.new(nil, "PayPal did not tell us which payment this is. You have not been charged.") if @paypal_id.blank?

        existing = Order.find_by(stripe_checkout_session_id: reference)
        return Outcome.new(existing, nil) if existing

        paypal_order = @client.get_order(@paypal_id)
        cart = Cart.find_by(id: unit(paypal_order)["custom_id"])
        return refuse("We could not find your cart. You have not been charged.") unless cart

        paypal_order = settle(paypal_order, cart)
        return paypal_order if paypal_order.is_a?(Outcome)

        make_order(paypal_order, cart)
      rescue PaypalClient::Error => e
        Rails.logger&.error("[parallex_cms commerce] PayPal #{@paypal_id}: #{e.message}")
        refuse("PayPal could not finish the payment: #{e.message} If PayPal says you paid, please contact us.")
      end

      private

      def reference
        "paypal-#{@paypal_id}"
      end

      def refuse(message)
        Outcome.new(nil, message)
      end

      def unit(paypal_order)
        Array(paypal_order["purchase_units"]).first || {}
      end

      # Moves an approved PayPal order to paid or held. Returns the PayPal order to build from, or an Outcome that refuses.
      def settle(paypal_order, cart)
        case paypal_order["status"]
        when "COMPLETED" then paypal_order # taken on an earlier visit that did not get as far as saving the order
        when "APPROVED"
          unless PaypalClient.money(PaypalCheckout.amount_cents(cart)) == unit(paypal_order).dig("amount", "value")
            return refuse("Your cart changed while you were at PayPal, so nothing was charged. Please check it and pay again.")
          end

          paypal_order["intent"] == "AUTHORIZE" ? @client.authorize_order(@paypal_id) : @client.capture_order(@paypal_id)
        else
          refuse("PayPal did not approve the payment, so nothing was charged.")
        end
      end

      def payments(paypal_order)
        unit(paypal_order)["payments"] || {}
      end

      def make_order(paypal_order, cart)
        authorization = Array(payments(paypal_order)["authorizations"]).first
        capture = Array(payments(paypal_order)["captures"]).first
        money = authorization || capture
        if money.nil? || %w[DECLINED FAILED DENIED VOIDED].include?(money["status"])
          return refuse("PayPal declined the payment, so nothing was charged. Please try another way to pay.")
        end

        order = OrderFromCheckoutSession.new(session_for(paypal_order, cart),
                                             extra: extra_attributes(authorization, capture)).call
        return Outcome.new(order, nil) if order

        refuse("We could not save your order. If PayPal says you paid, please contact us with PayPal order #{@paypal_id}.")
      rescue ActiveRecord::ActiveRecordError => e
        Rails.logger&.error("[parallex_cms commerce] PayPal #{@paypal_id} PAID BUT ORDER NOT SAVED: #{e.class}: #{e.message}")
        refuse("Your payment went through but we could not save the order. Please contact us with PayPal order #{@paypal_id}.")
      end

      # held: only authorized. pending: PayPal has the money on its way but not yet cleared. paid: done.
      def extra_attributes(authorization, capture)
        status = if authorization then :held
                 elsif capture["status"] == "COMPLETED" then :paid
                 else :pending
                 end
        {
          status: status, paid_at: (Time.current if status == :paid), payment_method: "PayPal", payment_provider: "paypal",
          paypal_order_id: @paypal_id, paypal_authorization_id: authorization&.dig("id"), paypal_capture_id: capture&.dig("id"),
          stripe_payment_intent_id: nil
        }
      end

      def session_for(paypal_order, cart)
        payer = paypal_order["payer"] || {}
        name = [payer.dig("name", "given_name"), payer.dig("name", "surname")].compact_blank.join(" ").presence
        Session.new(reference, { "cart_id" => cart.id.to_s },
                    Customer.new(cart.try(:email).presence || payer["email_address"], name), nil,
                    PaypalClient.cents(unit(paypal_order).dig("amount", "value")), nil, shipping_from(paypal_order))
      end

      # Only used when the cart itself has no address (PayPal was asked for it).
      def shipping_from(paypal_order)
        shipping = unit(paypal_order)["shipping"]
        return nil unless shipping && shipping["address"]

        address = shipping["address"]
        { name: shipping.dig("name", "full_name"),
          address: { line1: address["address_line_1"], line2: address["address_line_2"], city: address["admin_area_2"],
                     state: address["admin_area_1"], postal_code: address["postal_code"], country: address["country_code"] } }
      end
    end
  end
end
