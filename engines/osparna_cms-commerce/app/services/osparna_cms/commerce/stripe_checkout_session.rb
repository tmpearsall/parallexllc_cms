# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # Builds a Stripe-hosted Checkout Session from a cart's line items. Stripe collects
    # card details on its own page -- this app never sees, stores, or transmits raw
    # card data, so there's no PCI scope to worry about here.
    class StripeCheckoutSession
      def initialize(cart, success_url:, cancel_url:)
        @cart = cart
        @success_url = success_url
        @cancel_url = cancel_url
      end

      def create
        arguments = {
          mode: "payment",
          line_items: line_items,
          shipping_address_collection: { allowed_countries: OsparnaCms::Commerce.shipping_countries },
          success_url: @success_url,
          cancel_url: @cancel_url,
          metadata: { cart_id: @cart.id }
        }
        # A card hold lasts about seven days, so the owner has to confirm stock inside that.
        arguments[:payment_intent_data] = { capture_method: "manual" } if @cart.needs_hold?
        # Fills in the email the shopper already gave on the cart page, so she is not asked twice.
        arguments[:customer_email] = @cart.email if @cart.respond_to?(:email) && @cart.email.present?
        Stripe::Checkout::Session.create(arguments)
      end

      private

      def line_items
        @cart.cart_items.includes(variant: :product).map do |item|
          {
            quantity: item.quantity,
            price_data: {
              currency: "usd",
              unit_amount: item.unit_price_cents,
              product_data: {
                name: [item.variant.product.name, item.variant.label].compact.join(" - "),
                metadata: { cart_item_id: item.id }
              }
            }
          }
        end
      end
    end
  end
end
