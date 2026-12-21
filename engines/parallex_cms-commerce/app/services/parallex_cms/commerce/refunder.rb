# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Gives money back through Stripe and records it. Returns the Refund, or nil with a plain sentence in
    # `error`. Nothing is recorded unless Stripe accepted the refund.
    class Refunder
      attr_reader :error

      def initialize(order, amount_cents:, reason: nil, restock: false)
        @order = order
        @amount = amount_cents
        @reason = reason.to_s.strip.presence
        @restock = restock
      end

      def call
        return fail_with("This order has nothing left to refund.") unless @order.refundable?
        unless @amount.is_a?(Integer) && @amount.positive?
          return fail_with("Enter the amount to refund, such as 12.50.")
        end
        if @amount > @order.refundable_cents
          return fail_with("You can refund at most #{format('$%.2f', @order.refundable_cents / 100.0)} on this order.")
        end

        payment_intent = payment_intent_id
        return fail_with("Stripe has no payment for this order. If it was paid another way, refund it there.") unless payment_intent

        stripe = Stripe::Refund.create({ payment_intent: payment_intent, amount: @amount })
        record(stripe)
      rescue Stripe::StripeError => e
        fail_with("Stripe could not refund this payment: #{e.message} Nothing was changed.")
      end

      private

      def record(stripe)
        refund = nil
        Order.transaction do
          refund = @order.refunds.create!(amount_cents: @amount, reason: @reason, stripe_refund_id: stripe.id, restocked: restock!)
          @order.refunded_cents += @amount
          @order.status = :refunded if @order.refunded_cents >= @order.amount_paid_cents
          @order.save!
        end
        refund
      end

      def payment_intent_id
        return @order.stripe_payment_intent_id if @order.stripe_payment_intent_id.present?

        session = Stripe::Checkout::Session.retrieve(@order.stripe_checkout_session_id)
        id = session.payment_intent
        @order.update_column(:stripe_payment_intent_id, id) if id
        id
      end

      # Puts goods back on the shelf, only when the whole order is refunded and the owner asked.
      def restock!
        return false unless @restock && @amount == @order.refundable_cents && @order.refunds.none?

        @order.order_items.each do |item|
          product = Product.find_by(id: item.try(:product_id))
          next if product.nil? || product.made_to_order

          variant = product.variants.find { |v| v.label.to_s == item.variant_label.to_s }
          variant&.increment!(:stock_quantity, item.quantity)
        end
        true
      end

      def fail_with(message)
        @error = message
        nil
      end
    end
  end
end
