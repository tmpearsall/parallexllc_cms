# frozen_string_literal: true

require "erb"
require "rack"

module ParallexCms
  module Pages
    # While the owner has "coming soon" switched on, every visitor gets the announcement (HTTP 503, so
    # search engines know it is temporary) -- except the owner's screens and anyone who opened the
    # private preview link, who see the real site. Fails open: if the settings cannot be read the site
    # shows normally, so a database hiccup never hides a live shop.
    class ComingSoon
      COOKIE = "parallex_preview"
      # The owner's sign-in and screens, health checks, files, and Stripe's webhook never wait.
      OPEN_PATHS = %r{\A/(manage|admin|up|assets|rails/active_storage|shop/webhooks)(/|\z)}

      def initialize(app)
        @app = app
      end

      def call(env)
        request = Rack::Request.new(env)
        return @app.call(env) if request.path.match?(OPEN_PATHS)

        setting = current_setting
        return @app.call(env) unless setting&.coming_soon

        token = setting.preview_token.to_s
        if token != "" && secure_match?(request.params["preview"], token)
          return redirect_with_cookie(request, token)
        end
        return @app.call(env) if token != "" && secure_match?(request.cookies[COOKIE], token)

        page(setting)
      end

      private

      def current_setting
        return nil unless defined?(ParallexCms::Pages::Setting) && ParallexCms::Pages::Setting.table_exists?

        ParallexCms::Pages::Setting.current
      rescue StandardError
        nil
      end

      def secure_match?(given, token)
        given.to_s != "" && given.to_s.bytesize == token.bytesize && Rack::Utils.secure_compare(given.to_s, token)
      end

      def redirect_with_cookie(request, token)
        headers = { "location" => request.path, "cache-control" => "no-store" }
        Rack::Utils.set_cookie_header!(headers, COOKIE, { value: token, path: "/", httponly: true, same_site: :lax,
                                                         secure: request.ssl? })
        [302, headers, []]
      end

      def page(setting)
        h = ERB::Util.method(:html_escape)
        paragraphs = setting.message.to_s.split(/\r?\n\s*\r?\n/).map { |p| "<p>#{h.call(p.strip).gsub(/\r?\n/, '<br>')}</p>" }.join
        title = h.call(setting.headline.presence || "Coming soon")
        body = <<~HTML
          <!DOCTYPE html>
          <html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
          <meta name="robots" content="noindex"><title>#{title}</title>
          <style>
            body { margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
                   font-family: Georgia, "Times New Roman", serif; background: #fbfaf8; color: #1c1b1a; }
            main { max-width: 36rem; padding: 2rem 1.5rem; text-align: center; }
            h1 { font-size: 2.4rem; line-height: 1.2; margin: 0 0 1rem; }
            p { font-size: 1.3rem; line-height: 1.6; margin: 0 0 1rem; }
          </style></head>
          <body><main><h1>#{title}</h1>#{paragraphs}</main></body></html>
        HTML
        [503, { "content-type" => "text/html; charset=utf-8", "retry-after" => "3600", "cache-control" => "no-store",
                "x-robots-tag" => "noindex" }, [body]]
      end
    end
  end
end
