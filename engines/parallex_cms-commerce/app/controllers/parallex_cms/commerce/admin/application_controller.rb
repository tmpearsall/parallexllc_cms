# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # Everything under /shop/admin needs the site operator's login (parallex_cms-auth).
      # If that engine is not in the app the screens refuse to open (404) instead of
      # opening to the public.
      class ApplicationController < ParallexCms::Commerce::ApplicationController
        if defined?(ParallexCms::Auth::Authentication)
          include ParallexCms::Auth::Authentication
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
