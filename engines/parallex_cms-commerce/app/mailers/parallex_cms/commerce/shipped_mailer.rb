# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Tells the customer her order is on its way, with the tracking number. Plain text.
    class ShippedMailer < ApplicationMailer
      def shipped(order)
        @order = order
        @shop = ShopSetting.shop_name
        mail to: order.customer_email, reply_to: ShopSetting.owner_email.presence,
             subject: [@shop, "Your order ##{order.id} has shipped"].compact.join(" - ")
      end
    end
  end
end
