# frozen_string_literal: true

module ParallexCms
  module Booking
    # Plain-text mail to the shop owner. No layout: a note to one person.
    class OwnerMailer < ActionMailer::Base
      layout false

      # Same sender rule as the login engine's mail: the site's mail setup (MAIL_FROM, or the app's default),
      # and only when none is set a no-reply address on the site's own host, so a message never has a blank sender.
      default from: -> {
        ActionMailer::Base.default_params[:from].presence ||
          ENV["MAIL_FROM"].to_s.strip.presence ||
          "no-reply@#{ActionMailer::Base.default_url_options[:host] || "localhost"}"
      }

      def new_visit_request(visit_request, to)
        @visit_request = visit_request
        @admin_url = admin_visit_request_url(visit_request)
        name = OwnerNotifier.shop_name
        subject = [name && "[#{name}]", "Visit request from #{visit_request.name}"].compact.join(" ")
        mail to: to, reply_to: visit_request.email.presence, subject: subject
      end
    end
  end
end
