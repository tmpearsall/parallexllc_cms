# frozen_string_literal: true

require "osparna_cms/pages/coming_soon"

module OsparnaCms
  module Pages
    # Mounted at "/" and last, so every other engine's paths (/shop, /blog, /admin) win and a page
    # only answers what nothing else claims.
    class Engine < ::Rails::Engine
      isolate_namespace OsparnaCms::Pages

      initializer "osparna_cms_pages.coming_soon" do |app|
        app.middleware.use OsparnaCms::Pages::ComingSoon
      end

      # The menu helper is usable from the host app's own layout.
      initializer "osparna_cms_pages.menu_helper" do
        ActiveSupport.on_load(:action_view) { include OsparnaCms::Pages::MenuHelper }
      end
    end
  end
end
