# frozen_string_literal: true

module ParallexCms
  module Pages
    # /sitemap.xml and /robots.txt, for search engines.
    class SitemapsController < ApplicationController
      def show
        render xml: ParallexCms::Pages::Sitemap.xml(request.base_url)
      end

      def robots
        render plain: <<~TEXT
          User-agent: *
          Disallow: /manage
          Disallow: /admin
          Disallow: /shop/admin
          Disallow: /blog/admin
          Disallow: /booking/admin
          Disallow: /shop/cart
          Disallow: /shop/checkout

          Sitemap: #{request.base_url}/sitemap.xml
        TEXT
      end
    end
  end
end
