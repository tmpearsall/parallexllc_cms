# frozen_string_literal: true

module ParallexCms
  module Commerce
    # The receipt, sent to the customer when the owner asks. Plain text so it prints and reads anywhere.
    class ReceiptMailer < ApplicationMailer
      def receipt(order)
        @order = order
        @header = ShopSetting.receipt_header
        @note = ShopSetting.receipt_note
        shop = ShopSetting.shop_name
        mail to: order.customer_email, reply_to: ShopSetting.owner_email.presence,
             subject: [shop, "Receipt for order ##{order.id}"].compact.join(" - ")
      end
    end
  end
end
