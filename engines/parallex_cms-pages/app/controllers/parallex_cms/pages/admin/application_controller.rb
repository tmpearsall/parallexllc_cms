# frozen_string_literal: true

module ParallexCms
  module Pages
    module Admin
      # Everything under /manage needs the site operator's login (parallex_cms-auth). Without that engine
      # these screens refuse to open at all rather than opening to the public.
      class ApplicationController < ParallexCms::Pages::ApplicationController
        if defined?(ParallexCms::Auth::Authentication)
          include ParallexCms::Auth::Authentication
          restrict_to :pages
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
