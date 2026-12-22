# frozen_string_literal: true

module ParallexCms
  module Booking
    module Admin
      # Everything under /booking/admin needs the site operator's login (parallex_cms-auth).
      # If that engine is not in the app the screens refuse to open (404) instead of opening to the public.
      class ApplicationController < ParallexCms::Booking::ApplicationController
        if defined?(ParallexCms::Auth::Authentication)
          include ParallexCms::Auth::Authentication

          # Which kind of account may open a screen: the super admin, and anyone with this area.
          class_attribute :area, default: :support
          before_action { require_area(self.class.area) }
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
