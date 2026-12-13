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

        ActiveRecord::Base.transaction do
          order = Order.create!(
            customer_email: @stripe_session.customer_details&.email || @stripe_session.customer_email,
            stripe_checkout_session_id: @stripe_session.id,
            total_cents: @stripe_session.amount_total,
            status: :paid
          )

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
        end
      end
    end
  end
end
