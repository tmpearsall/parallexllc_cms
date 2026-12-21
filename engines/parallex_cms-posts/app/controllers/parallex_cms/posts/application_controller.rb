# frozen_string_literal: true

module ParallexCms
  module Posts
    class ApplicationController < ActionController::Base
      # Isolated engines don't inherit the host app's layouts/application on their own;
      # without this every view renders as a bare fragment with no <head> and no CSRF meta
      # tag (see the same note in the booking engine).
      layout "application"
      protect_from_forgery with: :exception
    end
  end
end
