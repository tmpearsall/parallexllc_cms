# frozen_string_literal: true

require "parallex_cms/pages/coming_soon"
require "parallex_cms/pages/redirector"
require "parallex_cms/pages/reserved_paths"
require "parallex_cms/pages/sitemap"

module ParallexCms
  module Pages
    # Mounted at "/" and last, so every other engine's paths (/shop, /blog, /admin) win and a page
    # only answers what nothing else claims.
    class Engine < ::Rails::Engine
      isolate_namespace ParallexCms::Pages

      initializer "parallex_cms_pages.coming_soon" do |app|
        app.middleware.use ParallexCms::Pages::ComingSoon
        app.middleware.use ParallexCms::Pages::Redirector
      end

      # The blog and the shop add their addresses to sitemap.xml when they are installed.
      config.after_initialize do
        if defined?(ParallexCms::Posts::Post)
          ParallexCms::Pages::Sitemap.add_source do
            [["/blog", nil]] + ParallexCms::Posts::Post.published.map { |post| ["/blog/#{post.slug}", post.updated_at] }
          end
        end
        if defined?(ParallexCms::Booking::VisitRequest)
          ParallexCms::Pages::Sitemap.add_source { [["/booking", nil]] }
        end
        if defined?(ParallexCms::Commerce::Product)
          ParallexCms::Pages::Sitemap.add_source do
            [["/shop", nil]] + ParallexCms::Commerce::Product.active.map { |product| ["/shop/products/#{product.id}", product.updated_at] }
          end
        end
      end

      # The menu helper is usable from the host app's own layout.
      initializer "parallex_cms_pages.menu_helper" do
        ActiveSupport.on_load(:action_view) do
          include ParallexCms::Pages::MenuHelper
          include ParallexCms::Pages::BusinessHelper
          include ParallexCms::Pages::IdentityHelper
        end
      end
    end
  end
end
