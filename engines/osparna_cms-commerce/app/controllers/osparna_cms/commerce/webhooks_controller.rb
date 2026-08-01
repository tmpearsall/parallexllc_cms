# frozen_string_literal: true

module OsparnaCms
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

        OrderFromCheckoutSession.new(event.data.object).call if event.type == "checkout.session.completed"

        head :ok
      rescue JSON::ParserError, Stripe::SignatureVerificationError
        head :bad_request
      end
    end
  end
end
