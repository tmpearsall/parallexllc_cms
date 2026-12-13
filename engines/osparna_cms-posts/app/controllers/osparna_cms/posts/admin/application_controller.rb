# frozen_string_literal: true

module OsparnaCms
  module Posts
    module Admin
      # Everything under /blog/admin needs the site operator's login (osparna_cms-auth).
      # If that engine is not in the app, these screens refuse to open at all rather than
      # opening to the public -- the safe way to fail.
      class ApplicationController < OsparnaCms::Posts::ApplicationController
        if defined?(OsparnaCms::Auth::Authentication)
          include OsparnaCms::Auth::Authentication
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
