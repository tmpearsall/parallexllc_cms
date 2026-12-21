# frozen_string_literal: true

module ParallexCms
  module Commerce
    class WebhooksController < ApplicationController
      skip_before_action :verify_authenticity_token

      # Stripe, not the browser, calls this -- signature verification (not a CSRF
      # token) is what proves the request is genuinely from Stripe.
      def stripe
        event = Stripe::Webhook.construct_event(
          request.body.read,
          request.headers["Stripe-Signature"],
          ENV.fetch("STRIPE_WEBHOOK_SECRET")
        )

        case event.type
        when "checkout.session.completed" then OrderFromCheckoutSession.new(event.data.object).call
        # Stripe lets a card hold lapse after about a week. Show the order as cancelled, not as waiting forever.
        when "payment_intent.canceled" then Order.hold_released_by_stripe(event.data.object.id)
        end

        head :ok
      rescue JSON::ParserError, Stripe::SignatureVerificationError
        head :bad_request
      end
    end
  end
end
