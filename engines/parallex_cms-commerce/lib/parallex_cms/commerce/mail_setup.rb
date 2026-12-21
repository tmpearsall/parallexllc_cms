# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Points Action Mailer at the shop's mail service, from environment variables the person who runs
    # the site sets (in Render, for example). Nothing here is a secret kept in code.
    #
    # Postmark (the simple way):
    #   POSTMARK_SERVER_TOKEN  the "Server API token" of a Postmark server. Postmark's mail server
    #                          takes it as both user name and password, so nothing else is needed.
    #
    # Any other mail service:
    #   SMTP_ADDRESS   the mail server's host name
    #   SMTP_PORT      defaults to 587
    #   SMTP_USERNAME / SMTP_PASSWORD
    #
    # Either way:
    #   MAIL_FROM      the address mail is sent from. Mail services only accept an address they have
    #                  verified. With plain SMTP, if this is not set and SMTP_USERNAME is an email
    #                  address, that is used.
    #
    # If both are set, SMTP_ADDRESS wins.
    module MailSetup
      POSTMARK_HOST = "smtp.postmarkapp.com"

      def self.configured?(env = ENV)
        smtp?(env) || postmark?(env)
      end

      def self.from_address(env = ENV)
        explicit = env["MAIL_FROM"].to_s.strip
        return explicit unless explicit.empty?
        return nil unless smtp?(env)

        username = env["SMTP_USERNAME"].to_s.strip
        username.include?("@") ? username : nil
      end

      # `mailer` is ActionMailer::Base (or a stand-in with the same few settings).
      def self.apply(mailer, env = ENV)
        settings = smtp_settings(env)
        return false unless settings

        mailer.delivery_method = :smtp
        mailer.raise_delivery_errors = true
        mailer.smtp_settings = settings

        from = from_address(env)
        mailer.default(from: from) if from
        true
      end

      def self.smtp?(env)
        env["SMTP_ADDRESS"].to_s.strip != ""
      end

      def self.postmark?(env)
        env["POSTMARK_SERVER_TOKEN"].to_s.strip != ""
      end

      def self.smtp_settings(env)
        # A mail server that is down must not hold up a customer's page or Stripe's webhook for long.
        timeouts = { open_timeout: 5, read_timeout: 10 }

        if smtp?(env)
          {
            address: env["SMTP_ADDRESS"].strip,
            port: (env["SMTP_PORT"].to_s.strip.presence || 587).to_i,
            user_name: env["SMTP_USERNAME"].to_s.strip.presence,
            password: env["SMTP_PASSWORD"].presence,
            authentication: (:plain if env["SMTP_USERNAME"].to_s.strip != ""),
            enable_starttls_auto: true
          }.compact.merge(timeouts)
        elsif postmark?(env)
          token = env["POSTMARK_SERVER_TOKEN"].strip
          { address: POSTMARK_HOST, port: 587, user_name: token, password: token,
            authentication: :plain, enable_starttls_auto: true }.merge(timeouts)
        end
      end
      private_class_method :smtp?, :postmark?, :smtp_settings
    end
  end
end
