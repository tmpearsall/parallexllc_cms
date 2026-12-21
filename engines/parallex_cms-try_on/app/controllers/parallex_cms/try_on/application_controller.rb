# frozen_string_literal: true

module ParallexCms
  module TryOn
    class ApplicationController < ActionController::Base
      # isolate_namespace scopes this engine's url/polymorphic-path resolution to its
      # OWN route set by default -- Active Storage's blob/representation routes live in
      # the host app's main_app routes, not this engine's, so image_tag/url_for on an
      # attachment fails with "undefined method `attachment_url`" without this. Standard
      # fix for isolated engines that need host-app routes (same pattern real engine
      # gems like ActiveAdmin and Spree use).
      include Rails.application.routes.url_helpers

      # Also does NOT automatically inherit the host app's `layouts/application` --
      # without this, views render as bare HTML fragments (no <html>/<head>, no CSRF
      # meta tag). Verified empirically against Rails 8.1.3, not just assumed.
      layout "application"
    end
  end
end
