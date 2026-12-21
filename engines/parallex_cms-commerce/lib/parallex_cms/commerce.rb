# frozen_string_literal: true

require "bigdecimal"
require "stripe"
require "parallex_cms/commerce/mail_setup"
require "parallex_cms/commerce/personalization_summary"
require "parallex_cms/commerce/engine"

module ParallexCms
  module Commerce
    class Error < StandardError; end

    # Countries Stripe Checkout will ship to (two-letter codes). United States only until a shop
    # says otherwise: in an initializer, `ParallexCms::Commerce.shipping_countries = %w[US CA]`.
    class << self
      attr_writer :shipping_countries

      def shipping_countries
        @shipping_countries || %w[US]
      end
    end

    # "49.99", "$1,250" or "12" -> whole cents. Returns nil for anything that is not a
    # plain non-negative amount, so the model's own validation rejects it.
    def self.dollars_to_cents(value)
      text = value.to_s.delete("$, ").strip
      return nil unless text.match?(/\A\d+(\.\d{1,2})?\z/)

      (BigDecimal(text) * 100).to_i
    end
  end
end
