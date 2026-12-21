# frozen_string_literal: true

module ParallexCms
  module Posts
    module Admin
      # Everything under /blog/admin needs the site operator's login (parallex_cms-auth).
      # If that engine is not in the app, these screens refuse to open at all rather than
      # opening to the public -- the safe way to fail.
      class ApplicationController < ParallexCms::Posts::ApplicationController
        if defined?(ParallexCms::Auth::Authentication)
          include ParallexCms::Auth::Authentication
          restrict_to :posts
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
