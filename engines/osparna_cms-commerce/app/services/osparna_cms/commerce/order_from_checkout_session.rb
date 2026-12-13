# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # Turns a completed Stripe Checkout Session into a real Order -- called from the
    # webhook, not the success redirect, since only the webhook is guaranteed to fire
    # (a customer can close the tab right after paying and never hit the success page).
    class OrderFromCheckoutSession
      def initialize(stripe_session)
        @stripe_session = stripe_session
      end

      def call
        return if Order.exists?(stripe_checkout_session_id: @stripe_session.id) # webhooks can redeliver

        cart = Cart.find_by(id: @stripe_session.metadata["cart_id"])
        return unless cart

        order = ActiveRecord::Base.transaction do
          order = Order.create!(order_attributes)

          cart.cart_items.includes(variant: :product).each do |item|
            order.order_items.create!(
              product_name: item.variant.product.name,
              variant_label: item.variant.label,
              personalization_text: item.personalization_text,
              quantity: item.quantity,
              unit_price_cents: item.unit_price_cents
            )
            item.variant.decrement!(:stock_quantity, item.quantity) unless item.variant.product.made_to_order
          end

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
        Rails.logger&.error("[osparna_cms commerce] owner email (new_order) skipped: #{e.class}: #{e.message}")
      end

      def order_attributes
        attributes = {
          customer_email: @stripe_session.customer_details&.email || @stripe_session.customer_email,
          customer_name: read(shipping, :name) || read(@stripe_session.customer_details, :name),
          stripe_checkout_session_id: @stripe_session.id,
          total_cents: @stripe_session.amount_total,
          status: :paid
        }.merge(shipping_attributes)

        # The customer has already paid by the time this runs, so an order must never fail to save
        # because a shop has not yet run the upgrade that adds a column. Skip what it cannot hold.
        attributes.slice(*Order.column_names.map(&:to_sym))
      end

      def shipping_attributes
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

      def read(object, key)
        object && object[key]
      end
    end
  end
end
