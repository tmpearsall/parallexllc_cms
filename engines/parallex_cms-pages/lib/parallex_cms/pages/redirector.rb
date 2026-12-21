# frozen_string_literal: true

require "rack"

module ParallexCms
  module Pages
    # Sends visitors who ask for an old address to the new one with a permanent redirect (HTTP 301). Only
    # reads (GET and HEAD) are redirected, the owner's screens are never touched, and a live published page
    # at the same address always wins over a redirect. Fails open: if the table cannot be read the site
    # answers normally.
    class Redirector
      SKIP = %r{\A/(manage|admin|up|assets|rails/active_storage)(/|\z)}

      def initialize(app)
        @app = app
      end

      def call(env)
        return @app.call(env) unless %w[GET HEAD].include?(env["REQUEST_METHOD"])

        path = env["PATH_INFO"].to_s
        return @app.call(env) if path.match?(SKIP)

        target = target_for(path)
        return @app.call(env) unless target

        query = env["QUERY_STRING"].to_s
        location = query.empty? || target.include?("?") ? target : "#{target}?#{query}"
        [301, { "location" => location, "cache-control" => "public, max-age=3600", "content-type" => "text/plain" }, []]
      end

      private

      def target_for(path)
        return nil unless defined?(ParallexCms::Pages::Redirect) && ParallexCms::Pages::Redirect.table_exists?

        target = ParallexCms::Pages::Redirect.target_for(path)
        return nil if target.nil?
        return nil if ParallexCms::Pages::Page.find_public(path.delete_prefix("/"))

        target
      rescue StandardError
        nil
      end
    end
  end
end
