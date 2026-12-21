# frozen_string_literal: true

module OsparnaCms
  module Pages
    module Admin
      # Everything under /manage needs the site operator's login (osparna_cms-auth). Without that engine
      # these screens refuse to open at all rather than opening to the public.
      class ApplicationController < OsparnaCms::Pages::ApplicationController
        if defined?(OsparnaCms::Auth::Authentication)
          include OsparnaCms::Auth::Authentication
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
