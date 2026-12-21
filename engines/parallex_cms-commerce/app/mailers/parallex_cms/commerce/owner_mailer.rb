# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Emails to the shop owner. Each takes the address to send to, so the owner can change it in the
    # admin without anything here knowing where it is kept.
    class OwnerMailer < ApplicationMailer
      def new_quote_request(quote_request, to)
        @quote_request = quote_request
        @admin_url = admin_quote_request_url(quote_request)
        # Reply goes straight to the buyer.
        mail to: to, reply_to: quote_request.email,
             subject: subject_for("New quote request: #{quote_request.item} (#{quote_request.asker})")
      end

      def new_order(order, to)
        @order = order
        @admin_url = admin_order_url(order)
        mail to: to, subject: subject_for("New order ##{order.id}: #{number_to_currency(order.total_cents / 100.0)}")
      end

      def test_message(to)
        mail to: to, subject: subject_for("Test email from your shop")
      end

      private

      # One person may own several shops, so the subject starts with this shop's name when it has one.
      def subject_for(text)
        name = ShopSetting.shop_name
        [name && "[#{name}]", text].compact.join(" ").squish
      end

      def number_to_currency(amount)
        ActiveSupport::NumberHelper.number_to_currency(amount)
      end
    end
  end
end
