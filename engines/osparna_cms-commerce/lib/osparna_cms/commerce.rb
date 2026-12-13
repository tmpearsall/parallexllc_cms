# frozen_string_literal: true

require "bigdecimal"
require "stripe"
require "osparna_cms/commerce/engine"

module OsparnaCms
  module Commerce
    class Error < StandardError; end

    # "49.99", "$1,250" or "12" -> whole cents. Returns nil for anything that is not a
    # plain non-negative amount, so the model's own validation rejects it.
    def self.dollars_to_cents(value)
      text = value.to_s.delete("$, ").strip
      return nil unless text.match?(/\A\d+(\.\d{1,2})?\z/)

      (BigDecimal(text) * 100).to_i
    end
  end
end
