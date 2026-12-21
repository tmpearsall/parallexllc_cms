# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Emails the customer that her order shipped. Never raises: the order is already marked shipped
    # and a mail problem must not undo that. Returns true when the mail went out.
    module ShipmentNotice
      def self.available?
        MailSetup.configured? && MailSetup.from_address.present?
      end

      def self.deliver(order)
        return false if order.customer_email.blank? || !available?

        ShippedMailer.shipped(order).deliver_now
        true
      rescue StandardError => e
        Rails.logger&.error("[parallex_cms commerce] shipped email failed: #{e.class}: #{e.message}")
        false
      end
    end
  end
end
