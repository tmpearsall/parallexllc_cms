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

          # Which kind of account may open a screen. Unless a controller says otherwise it is the
          # super admin only (settings, shipping, tax, discount codes, refunds), so a new screen is
          # closed by default. Others set `self.area = :catalog` or `:support`.
          class_attribute :area, default: :shop_setup
          before_action { require_area(self.class.area) }
        else
          before_action { head :not_found }
        end
      end
    end
  end
end
