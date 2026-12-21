# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Emails the shop owner about something that just happened. It is called after a quote request or a
    # paid order is already saved, and it never raises: a broken mail server must not lose a quote or
    # turn a paid order into an error. A failure is written to the log and nothing else happens.
    module OwnerNotifier
      KINDS = %i[new_quote_request new_order].freeze

      # Returns true when an email was handed to the mail server, false otherwise.
      def self.notify(kind, record)
        # A typo in the code is a developer's mistake and must be loud, not swallowed with mail errors.
        raise ArgumentError, "unknown kind: #{kind.inspect}" unless KINDS.include?(kind)

        deliver(kind, record)
      end

      def self.deliver(kind, record)
        to = ShopSetting.owner_email
        return false if to.blank?

        OwnerMailer.public_send(kind, record, to).deliver_now
        true
      rescue StandardError => e
        Rails.logger&.error("[parallex_cms commerce] owner email (#{kind}) failed: #{e.class}: #{e.message}")
        false
      end
      private_class_method :deliver
    end
  end
end
