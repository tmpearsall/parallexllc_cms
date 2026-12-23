# frozen_string_literal: true

require "erb"
require "time"

module ParallexCms
  module Pages
    # Builds sitemap.xml: every public address, so search engines find all of it. Other features add their
    # own addresses through `Sitemap.sources` (a callable that returns [[path, last_changed_at], ...]); the
    # blog and the shop do this when they are installed.
    module Sitemap
      @sources = []

      class << self
        attr_reader :sources

        def add_source(callable = nil, &block)
          @sources << (callable || block)
        end

        # [[path, time], ...] for the whole site, home page first, no repeats.
        def entries
          list = [["/", home_time]]
          list.concat(page_entries)
          sources.each do |source|
            list.concat(Array(source.call))
          rescue StandardError
            next
          end
          list.uniq(&:first)
        end

        def xml(base_url)
          urls = entries.map do |path, time|
            loc = ERB::Util.html_escape("#{base_url.to_s.chomp('/')}#{path}")
            lastmod = time ? "<lastmod>#{time.utc.iso8601}</lastmod>" : ""
            "  <url><loc>#{loc}</loc>#{lastmod}</url>"
          end
          %(<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n#{urls.join("\n")}\n</urlset>\n)
        end

        private

        def home_time
          ParallexCms::Pages::Page.home_page&.updated_at
        end

        def page_entries
          top = ParallexCms::Pages::Page.published.top_level.where(home: false).order(:position, :id).to_a
          top_ids = top.map(&:id)
          subs = ParallexCms::Pages::Page.published.where(parent_id: top_ids).order(:position, :id).to_a
          (top + subs).reject(&:link?).map { |page| [page.url_path, page.updated_at] }
        end
      end
    end
  end
end
