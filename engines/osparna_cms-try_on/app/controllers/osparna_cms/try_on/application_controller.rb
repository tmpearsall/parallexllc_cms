# frozen_string_literal: true

module OsparnaCms
  module TryOn
    class ApplicationController < ActionController::Base
      # isolate_namespace scopes this engine's url/polymorphic-path resolution to its
      # OWN route set by default -- Active Storage's blob/representation routes live in
      # the host app's main_app routes, not this engine's, so image_tag/url_for on an
      # attachment fails with "undefined method `attachment_url`" without this. Standard
      # fix for isolated engines that need host-app routes (same pattern real engine
      # gems like ActiveAdmin and Spree use).
      include Rails.application.routes.url_helpers
    end
  end
end
