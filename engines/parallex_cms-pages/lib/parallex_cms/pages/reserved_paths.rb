# frozen_string_literal: true

module ParallexCms
  module Pages
    # Addresses that belong to Rails itself, never to a page. Uploaded pictures are served from /rails/active_storage/...
    # by a route Rails adds after the site's own, so without this the pages catch-all answers them "not found" and
    # every picture on the site is broken.
    module ReservedPaths
      PREFIXES = %w[/rails/].freeze

      def self.reserved?(path)
        PREFIXES.any? { |prefix| path.to_s.start_with?(prefix) }
      end

      # For a route: true when the address may be a page.
      def self.page_address
        ->(request) { !reserved?(request.path) }
      end
    end
  end
end
