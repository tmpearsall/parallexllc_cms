# frozen_string_literal: true

module ParallexCms
  module Auth
    class ApplicationMailer < ActionMailer::Base
      layout "mailer"

      # Mail goes out from the address the site's mail setup names (MAIL_FROM, or one the app sets
      # as the default). Only when none is set does it fall back to a no-reply address on the site's
      # own host, so a message is never built with a blank sender. A mail service may still refuse
      # an address it has not verified: set MAIL_FROM to a verified one.
      default from: -> {
        ActionMailer::Base.default_params[:from].presence ||
          ENV["MAIL_FROM"].to_s.strip.presence ||
          "no-reply@#{ActionMailer::Base.default_url_options[:host] || "localhost"}"
      }
    end
  end
end
