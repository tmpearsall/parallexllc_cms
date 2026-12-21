# frozen_string_literal: true

module ParallexCms
  module Booking
    class ApplicationController < ActionController::Base
      # An isolated engine's ApplicationController does NOT automatically inherit the
      # host app's `layouts/application` -- without this, views render as bare HTML
      # fragments with no <html>/<head>, and no CSRF meta tag (so any POST from this
      # engine's own JS fails authenticity checks). Verified empirically against Rails
      # 8.1.3, not just assumed from the guides.
      layout "application"
      protect_from_forgery with: :exception
    end
  end
end
