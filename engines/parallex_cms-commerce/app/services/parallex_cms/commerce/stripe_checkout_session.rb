# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Builds a Stripe-hosted Checkout Session from a cart's line items. Stripe collects
    # card details on its own page -- this app never sees, stores, or transmits raw
    # card data, so there's no PCI scope to worry about here.
    class StripeCheckoutSession
      # pricing: a Pricing::Result when the cart already knows the address. Then Stripe is given the
      # shipping, tax and discount as they were shown on the cart, and does not ask for an address.
      def initialize(cart, success_url:, cancel_url:, pricing: nil)
        @cart = cart
        @pricing = pricing
        @success_url = success_url
        @cancel_url = cancel_url
      end

      def create
        arguments = {
          mode: "payment",
          line_items: line_items,
          success_url: @success_url,
          cancel_url: @cancel_url,
          metadata: { cart_id: @cart.id }
        }
        if @pricing
          arguments[:discounts] = [{ coupon: discount_coupon.id }] if @pricing.discount_cents.positive?
        else
          arguments[:shipping_address_collection] = { allowed_countries: ParallexCms::Commerce.shipping_countries }
        end
        # A card hold lasts about seven days, so the owner has to confirm stock inside that.
        arguments[:payment_intent_data] = { capture_method: "manual" } if @cart.needs_hold?
        # Fills in the email the shopper already gave on the cart page, so she is not asked twice.
        arguments[:customer_email] = @cart.email if @cart.respond_to?(:email) && @cart.email.present?
        Stripe::Checkout::Session.create(arguments)
      end

      private

      # A one-time amount off, made for this checkout. Stripe cannot take a negative line, so the discount
      # goes in as a coupon.
      def discount_coupon
        Stripe::Coupon.create(amount_off: @pricing.discount_cents, currency: "usd", duration: "once",
                              name: @pricing.coupon&.code || "Discount")
      end

      def extra_lines
        return [] unless @pricing

        lines = []
        lines << charge_line(@pricing.shipping_label || "Shipping", @pricing.shipping_cents) if @pricing.shipping_cents.positive?
        lines << charge_line("Sales tax", @pricing.tax_cents) if @pricing.tax_cents.positive?
        lines
      end

      def charge_line(name, cents)
        { quantity: 1, price_data: { currency: "usd", unit_amount: cents, product_data: { name: name } } }
      end

      def line_items
        goods_lines + extra_lines
      end

      def goods_lines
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
