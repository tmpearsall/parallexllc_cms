# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # Emails to the shop owner. Each takes the address to send to, so the owner can change it in the
    # admin without anything here knowing where it is kept.
    class OwnerMailer < ApplicationMailer
      def new_quote_request(quote_request, to)
        @quote_request = quote_request
        @admin_url = admin_quote_request_url(quote_request)
        # Reply goes straight to the buyer.
        mail to: to, reply_to: quote_request.email,
             subject: "New quote request: #{quote_request.item} (#{quote_request.asker})".squish
      end

      def new_order(order, to)
        @order = order
        @admin_url = admin_order_url(order)
        mail to: to, subject: "New order ##{order.id}: #{number_to_currency(order.total_cents / 100.0)}".squish
      end

      def test_message(to)
        mail to: to, subject: "Test email from your shop"
      end

      private

      def number_to_currency(amount)
        ActiveSupport::NumberHelper.number_to_currency(amount)
      end
    end
  end
end
