# frozen_string_literal: true

module OsparnaCms
  module Commerce
    module Admin
      # Everything under /shop/admin needs the site operator's login (osparna_cms-auth).
      # If that engine is not in the app the screens refuse to open (404) instead of
      # opening to the public.
      class ApplicationController < OsparnaCms::Commerce::ApplicationController
        if defined?(OsparnaCms::Auth::Authentication)
          include OsparnaCms::Auth::Authentication
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
