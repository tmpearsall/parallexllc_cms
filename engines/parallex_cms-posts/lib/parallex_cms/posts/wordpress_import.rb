# frozen_string_literal: true

require "nokogiri"
require "uri"

module ParallexCms
  module Posts
    # Reads WordPress's "Tools > Export" file (WXR, an XML file) and makes posts here, and pages too when the
    # pages feature is installed. Reads first, saves only when told to. Posts or pages whose address already
    # exists are left alone. Pictures are not copied: they keep pointing at the old site until it is taken
    # down, so copy them into the media library first.
    #
    # An old address that is now somewhere else gets a 301 redirect (when the pages feature is installed),
    # so links and search results from the old site keep working.
    class WordPressImport
      Item = Struct.new(:id, :kind, :title, :slug, :body, :summary, :status, :date, :author, :old_path, :parent_id, keyword_init: true)

      MAX_BYTES = 20_000_000
      BLOCK_TAGS = /<(p|div|ul|ol|h[1-6]|blockquote|table|figure)[\s>]/i

      attr_reader :notes

      def initialize(xml)
        @xml = xml.to_s
        @notes = []
      end

      def fatal
        return "Choose the file WordPress made under Tools, Export." if @xml.strip.empty?
        return "That file is too large (over 20 MB). Export posts and pages in parts." if @xml.bytesize > MAX_BYTES
        return "That does not look like a WordPress export file." unless items

        nil
      end

      def items
        @items ||= parse
      end

      def counts
        { posts: items.count { |i| i.kind == "post" }, pages: items.count { |i| i.kind == "page" && pages? } }
      end

      def pages? = defined?(ParallexCms::Pages::Page) && ParallexCms::Pages::Page.table_exists?

      # Saves what is new. Returns { posts:, pages:, skipped:, failed: } and fills notes.
      def import!
        done = { posts: 0, pages: 0, skipped: 0, failed: 0 }
        slugs = {}
        items.each do |item|
          if item.kind == "post"
            outcome = import_post(item)
            tally(done, outcome, :posts, item)
          elsif pages?
            outcome = import_page(item, slugs)
            tally(done, outcome, :pages, item)
          end
        end
        @notes << "Pictures in the text still point at the old site. Copy them across before you close it." if items.any? { |i| i.body.to_s.include?("<img") }
        done
      end

      private

      def tally(done, outcome, key, item)
        case outcome
        when :created then done[key] += 1
        when :skipped
          done[:skipped] += 1
          @notes << "#{item.title.to_s.truncate(60)}: an item with that address is already here, left alone."
        else
          done[:failed] += 1
          @notes << "#{item.title.to_s.truncate(60)}: #{outcome}"
        end
      end

      def import_post(item)
        return :skipped if Post.exists?(slug: item.slug)

        post = Post.new(title: item.title.presence || "(no title)", slug: item.slug, body: item.body, summary: item.summary,
                        author: item.author, status: item.status == "publish" ? "published" : "draft",
                        published_at: (item.date if item.status == "publish"))
        return post.errors.full_messages.to_sentence unless post.save

        redirect(item, "/blog/#{post.slug}") if post.published?
        :created
      end

      def import_page(item, slugs)
        parent = parent_page(item, slugs)
        return :skipped if ParallexCms::Pages::Page.exists?(slug: item.slug, parent_id: parent&.id)

        page = ParallexCms::Pages::Page.new(title: item.title.presence || "(no title)", slug: item.slug, body: item.body,
                                           status: item.status == "publish" ? "published" : "draft", parent: parent)
        return page.errors.full_messages.to_sentence unless page.save

        slugs[item.id] = page
        redirect(item, page.url_path) if page.status == "published"
        :created
      end

      # A page under another page, when that parent is a top-level page here (the pages feature goes two deep).
      def parent_page(item, slugs)
        return nil if item.parent_id.to_s.empty? || item.parent_id == "0"

        parent = slugs[item.parent_id] || existing_top_level_page(item.parent_id)
        return parent if parent && parent.parent_id.nil?

        @notes << "#{item.title.to_s.truncate(60)}: its parent page was not found at the top level, so it was added at the top."
        nil
      end

      # On a second run the parent was made the first time: find it by its address.
      def existing_top_level_page(wp_id)
        parent_item = items.find { |candidate| candidate.id == wp_id && candidate.kind == "page" }
        parent_item && ParallexCms::Pages::Page.find_by(slug: parent_item.slug, parent_id: nil)
      end

      def redirect(item, new_path)
        return unless item.old_path.present? && defined?(ParallexCms::Pages::Redirect) && ParallexCms::Pages::Redirect.table_exists?
        return if item.old_path.chomp("/") == new_path.chomp("/")

        ParallexCms::Pages::Redirect.record(item.old_path, new_path)
      rescue ActiveRecord::RecordInvalid
        nil
      end

      def parse
        doc = Nokogiri::XML(@xml) { |config| config.nonet } # entities are not expanded, so a hostile file cannot read files
        return nil unless doc.root && doc.root.name == "rss" && doc.at_xpath("//channel/item")

        doc.xpath("//channel/item").filter_map do |node|
          kind = node.at_xpath("wp:post_type")&.text
          next unless %w[post page].include?(kind)

          status = node.at_xpath("wp:status")&.text.to_s
          next if status == "trash" || status == "auto-draft"

          title = node.at_xpath("title")&.text.to_s.strip
          slug = node.at_xpath("wp:post_name")&.text.to_s.strip.presence || title.parameterize
          slug = "item-#{node.at_xpath('wp:post_id')&.text}" if slug.blank?
          Item.new(id: node.at_xpath("wp:post_id")&.text.to_s, kind: kind, title: title, slug: slug.downcase,
                   body: clean(node.at_xpath("content:encoded")&.text), summary: plain(node.at_xpath("excerpt:encoded")&.text),
                   status: status == "publish" ? "publish" : "draft", date: parse_date(node), author: node.at_xpath("dc:creator")&.text,
                   old_path: old_path(node.at_xpath("link")&.text), parent_id: node.at_xpath("wp:post_parent")&.text.to_s)
        end
      end

      def parse_date(node)
        text = node.at_xpath("wp:post_date_gmt")&.text.to_s
        text = node.at_xpath("wp:post_date")&.text.to_s if text.empty? || text.start_with?("0000")
        Time.zone ? Time.zone.parse(text) : Time.parse(text)
      rescue ArgumentError
        nil
      end

      def old_path(link)
        path = URI.parse(link.to_s.strip).path
        path.to_s.length > 1 ? path.chomp("/") : nil
      rescue URI::InvalidURIError
        nil
      end

      def plain(text)
        text.to_s.gsub(/<[^>]+>/, " ").squish.presence
      end

      # WordPress keeps block markers in comments and, in older posts, paragraphs as blank lines.
      def clean(html)
        text = html.to_s.gsub(/<!--\s*\/?wp:.*?-->/m, "").gsub(%r{\[/?caption[^\]]*\]}, "")
        text = text.strip
        return text if text.match?(BLOCK_TAGS)

        text.split(/\n{2,}/).map { |para| "<p>#{para.strip.gsub("\n", "<br>")}</p>" }.join("\n")
      end
    end
  end
end
