# frozen_string_literal: true

require "securerandom"

module ParallexCms
  module Pages
    # The one row of site-wide switches. Coming soon hides the site from the public; the owner and
    # anyone with the preview link still see it.
    class Setting < ApplicationRecord
      self.table_name_prefix = "parallex_cms_pages_"
      self.table_name = "parallex_cms_pages_settings"

      before_create { self.preview_token = SecureRandom.hex(16) if preview_token.blank? }

      def self.current
        first || create!(headline: "Coming soon", message: "We are getting ready. Please check back soon.")
      end

      def new_preview_token!
        update!(preview_token: SecureRandom.hex(16))
      end
    end
  end
end
