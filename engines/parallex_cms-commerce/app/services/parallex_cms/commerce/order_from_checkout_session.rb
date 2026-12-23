# frozen_string_literal: true

require_relative "order_lines"

module ParallexCms
  module Commerce
    # Turns a completed Stripe Checkout Session into a real Order -- called from the
    # webhook, not the success redirect, since only the webhook is guaranteed to fire
    # (a customer can close the tab right after paying and never hit the success page).
    class OrderFromCheckoutSession
      # extra: attributes that replace the Stripe ones, for a payment made another way (PayPal).
      def initialize(stripe_session, extra: {})
        @stripe_session = stripe_session
        @extra = extra
      end

      def call
        return if Order.exists?(stripe_checkout_session_id: @stripe_session.id) # webhooks can redeliver

        cart = Cart.find_by(id: @stripe_session.metadata["cart_id"])
        return unless cart

        @cart = cart
        @cart_source = cart.try(:source)
        @cart_phone = cart.try(:customer_phone)

        order = ActiveRecord::Base.transaction do
          held = cart.needs_hold?
          order = Order.create!(order_attributes(held))

          cart.cart_items.includes(variant: :product).each do |item|
            order.order_items.create!(OrderLines.attributes_for(item))
            OrderLines.take_from_stock(item)
          end

          Coupon.lookup(cart.coupon_code)&.use! if cart.try(:coupon_code).present?
          cart.update!(status: :converted)
          order
        end

        notify_owner(order)
        order
      end

      private

      # After the order is saved and the transaction is over: a slow or broken mail server must never
      # undo a paid order. OwnerNotifier already swallows mail errors; this also covers it not being loaded.
      def notify_owner(order)
        OwnerNotifier.notify(:new_order, order)
      rescue StandardError => e
        Rails.logger&.error("[parallex_cms commerce] owner email (new_order) skipped: #{e.class}: #{e.message}")
      end

      def order_attributes(held = false)
        attributes = {
          customer_email: @stripe_session.customer_details&.email || @stripe_session.customer_email,
          customer_name: read(shipping, :name) || read(@stripe_session.customer_details, :name),
          stripe_checkout_session_id: @stripe_session.id,
          total_cents: @stripe_session.amount_total,
          status: held ? :held : :paid,
          paid_at: (Time.current unless held),
          source: @cart_source,
          customer_phone: @cart_phone,
          payment_method: "Card (Stripe)",
          stripe_payment_intent_id: read(@stripe_session, :payment_intent)
        }.merge(shipping_attributes).merge(price_attributes).merge(@extra)

        # The customer has already paid by the time this runs, so an order must never fail to save
        # because a shop has not yet run the upgrade that adds a column. Skip what it cannot hold.
        attributes.slice(*Order.column_names.map(&:to_sym))
      end

      # The numbers the buyer was shown on the cart, kept as they were. Nothing here for carts made
      # before pricing existed.
      def price_attributes
        return {} unless @cart.try(:ship_line1).present?

        {
          subtotal_cents: @cart.total_cents,
          shipping_cents: @cart.shipping_cents,
          tax_cents: @cart.tax_cents,
          discount_cents: @cart.discount_cents,
          coupon_code: @cart.coupon_code,
          shipping_method: @cart.shipping_method
        }
      end

      def shipping_attributes
        # An address given on our cart is the one used; Stripe collected none.
        return cart_address if @cart.try(:ship_line1).present?

        address = read(shipping, :address)
        return {} unless address

        {
          shipping_name: read(shipping, :name),
          shipping_line1: read(address, :line1),
          shipping_line2: read(address, :line2),
          shipping_city: read(address, :city),
          shipping_state: read(address, :state),
          shipping_postal_code: read(address, :postal_code),
          shipping_country: read(address, :country)
        }
      end

      # Stripe moved this field in a newer API version. Which one arrives depends on the version the
      # shop's webhook endpoint is set to, so accept both places.
      def shipping
        read(read(@stripe_session, :collected_information), :shipping_details) || read(@stripe_session, :shipping_details)
      end

      def cart_address
        @cart.address_attributes.compact_blank.merge(shipping_name: @cart.ship_name)
      end

      def read(object, key)
        object && object[key]
      end
    end
  end
end
