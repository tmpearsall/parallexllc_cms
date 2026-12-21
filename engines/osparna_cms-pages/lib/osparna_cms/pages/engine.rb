# frozen_string_literal: true

require "osparna_cms/pages/coming_soon"
require "osparna_cms/pages/redirector"
require "osparna_cms/pages/sitemap"

module OsparnaCms
  module Pages
    # Mounted at "/" and last, so every other engine's paths (/shop, /blog, /admin) win and a page
    # only answers what nothing else claims.
    class Engine < ::Rails::Engine
      isolate_namespace OsparnaCms::Pages

      initializer "osparna_cms_pages.coming_soon" do |app|
        app.middleware.use OsparnaCms::Pages::ComingSoon
        app.middleware.use OsparnaCms::Pages::Redirector
      end

      # The blog and the shop add their addresses to sitemap.xml when they are installed.
      config.after_initialize do
        if defined?(OsparnaCms::Posts::Post)
          OsparnaCms::Pages::Sitemap.add_source do
            [["/blog", nil]] + OsparnaCms::Posts::Post.published.map { |post| ["/blog/#{post.slug}", post.updated_at] }
          end
        end
        if defined?(OsparnaCms::Commerce::Product)
          OsparnaCms::Pages::Sitemap.add_source do
            [["/shop", nil]] + OsparnaCms::Commerce::Product.active.map { |product| ["/shop/products/#{product.id}", product.updated_at] }
          end
        end
      end

      # The menu helper is usable from the host app's own layout.
      initializer "osparna_cms_pages.menu_helper" do
        ActiveSupport.on_load(:action_view) { include OsparnaCms::Pages::MenuHelper }
      end
    end
  end
end
