# frozen_string_literal: true

module OsparnaCms
  module Pages
    # /sitemap.xml and /robots.txt, for search engines.
    class SitemapsController < ApplicationController
      def show
        render xml: OsparnaCms::Pages::Sitemap.xml(request.base_url)
      end

      def robots
        render plain: <<~TEXT
          User-agent: *
          Disallow: /manage
          Disallow: /admin
          Disallow: /shop/admin
          Disallow: /blog/admin
          Disallow: /shop/cart
          Disallow: /shop/checkout

          Sitemap: #{request.base_url}/sitemap.xml
        TEXT
      end
    end
  end
end
