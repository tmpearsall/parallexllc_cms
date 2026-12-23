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

      # PayPal calls this too, once PAYPAL_WEBHOOK_ID is set. PayPal itself is asked whether the call is genuine.
      # Only one thing is needed from it: a held payment that PayPal let lapse shows as cancelled.
      def paypal
        body = request.body.read
        webhook_id = ENV.fetch("PAYPAL_WEBHOOK_ID", "").strip
        return head(:bad_request) if webhook_id.empty?

        headers = %w[PAYPAL-AUTH-ALGO PAYPAL-CERT-URL PAYPAL-TRANSMISSION-ID PAYPAL-TRANSMISSION-SIG PAYPAL-TRANSMISSION-TIME]
                  .to_h { |name| [name, request.headers[name]] }
        return head(:bad_request) unless PaypalClient.new.verify_webhook(headers: headers, body: body, webhook_id: webhook_id)

        event = JSON.parse(body)
        Order.hold_released_by_paypal(event.dig("resource", "id")) if event["event_type"] == "PAYMENT.AUTHORIZATION.VOIDED"
        head :ok
      rescue JSON::ParserError
        head :bad_request
      rescue PaypalClient::Error
        head :service_unavailable # PayPal tries again later
      end
    end
  end
end
