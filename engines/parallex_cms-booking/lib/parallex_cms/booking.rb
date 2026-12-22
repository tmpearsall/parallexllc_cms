# frozen_string_literal: true

require "parallex_cms/booking/engine"

module ParallexCms
  module Booking
    class Error < StandardError; end

    # "requests" (the default): a customer asks for a call and the owner agrees a time by phone.
    # "slots": a customer picks an exact time from the open hours. Set BOOKING_MODE=slots for this.
    def self.mode
      ENV["BOOKING_MODE"].to_s.strip.downcase == "slots" ? "slots" : "requests"
    end
  end
end
