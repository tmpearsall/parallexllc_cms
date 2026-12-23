# frozen_string_literal: true

module ParallexCms
  module Pages
    # One static page: About, Contact, Returns. The body is HTML written in the admin editor and
    # sanitized when shown. A page is public only when it is published. One published page can be the
    # home page, and any page can appear in the menu.
    #
    # Pages can sit under one other page, two levels deep (About, then About/Team). A sub-page is public
    # only while its parent is published too.
    class Page < ApplicationRecord
      self.table_name_prefix = "parallex_cms_pages_"

      STATUSES = %w[draft published].freeze
      # Paths other parts of the site answer, so a top-level page cannot take them.
      RESERVED_SLUGS = %w[manage admin shop blog book try-on up assets rails session sessions account cart checkout feed].freeze

      belongs_to :parent, class_name: "ParallexCms::Pages::Page", optional: true
      has_many :children, class_name: "ParallexCms::Pages::Page", foreign_key: :parent_id, inverse_of: :parent,
        dependent: :restrict_with_error

      # How wide the text runs. Standard suits most pages, narrow suits long reading, wide suits galleries.
      LAYOUTS = { "standard" => "46rem", "narrow" => "36rem", "wide" => "72rem" }.freeze

      belongs_to :social_image, class_name: "ParallexCms::Pages::Medium", optional: true

      before_validation :fill_slug
      before_save :make_only_home, if: :home?
      after_update :redirect_old_addresses

      validates :title, presence: true
      validates :slug, presence: true, uniqueness: { scope: :parent_id },
        format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, message: "can use only lowercase letters, numbers and dashes" }
      validates :slug, exclusion: { in: RESERVED_SLUGS, message: "is used by another part of the site" },
        if: -> { parent_id.nil? && !link? } # a link is never served at its slug, so it may share one
      validates :status, inclusion: { in: STATUSES }
      validates :layout, inclusion: { in: LAYOUTS.keys }
      validate :parent_is_allowed
      validate :link_is_an_address, if: -> { has_attribute?(:link_url) }
      before_validation { self.link_url = link_url.to_s.strip.presence if has_attribute?(:link_url) }

      scope :published, -> { where(status: "published") }
      scope :top_level, -> { where(parent_id: nil) }
      scope :in_menu, -> { published.top_level.where(show_in_menu: true).order(:position, :id) }

      def self.home_page
        published.find_by(home: true)
      end

      # The page a visitor asked for, "about" or "about/team", only if it and its parent are published.
      def self.find_public(path)
        segments = path.to_s.split("/").reject(&:blank?)
        return nil unless (1..2).cover?(segments.size)

        top = published.top_level.find_by(slug: segments[0])
        return top if top.nil? || segments.size == 1

        published.find_by(parent_id: top.id, slug: segments[1])
      end

      # Every page as [page, depth], each top-level page followed by its sub-pages, in menu order.
      def self.tree
        all = order(:position, :id).to_a
        all.select { |p| p.parent_id.nil? }.flat_map do |top|
          [[top, 0]] + all.select { |p| p.parent_id == top.id }.map { |child| [child, 1] }
        end
      end

      # Sub-pages the owner put in the menu, under this page's menu entry.
      def menu_children
        children.published.where(show_in_menu: true).order(:position, :id)
      end

      def published?
        status == "published"
      end

      def publish!
        update!(status: "published")
      end

      def unpublish!
        update!(status: "draft")
      end

      def menu_title
        menu_label.presence || title
      end

      # What the browser tab and search results show.
      def seo_title
        meta_title.presence || title
      end

      def seo_description
        meta_description.presence || ActionView::Base.full_sanitizer.sanitize(body.to_s).to_s.squish.truncate(155, separator: " ").presence || title
      end

      def max_width
        LAYOUTS.fetch(layout, LAYOUTS["standard"])
      end

      # "about" or "about/team".
      def path
        parent ? "#{parent.slug}/#{slug}" : slug
      end

      def url_path
        home? ? "/" : "/#{path}"
      end

      # A menu entry that goes somewhere else: another part of the site ("/shop") or another website.
      def link?
        has_attribute?(:link_url) && link_url.present?
      end

      # Where the menu sends a visitor.
      def menu_href
        link? ? link_url : url_path
      end

      # The owner's screens find a page by id, because two sub-pages under different parents may share a slug.
      def to_param
        id&.to_s
      end

      private

      def link_is_an_address
        return if link_url.blank?
        return if link_url.match?(%r{\A/(?!/)[^\s]*\z}) || link_url.match?(%r{\Ahttps://[^\s/]+[^\s]*\z})

        errors.add(:link_url, "must start with / (a page on this site, like /shop) or https:// (another website)")
      end

      def fill_slug
        self.slug = title.to_s.parameterize if slug.blank?
        self.slug = slug.to_s.strip.downcase
      end

      def make_only_home
        self.class.where(home: true).where.not(id: id).update_all(home: false)
      end

      # A published page that moves (new web address, new parent) leaves a 301 behind, and so do its
      # published sub-pages, because their addresses start with the parent's. Drafts were never public.
      def redirect_old_addresses
        return unless status_before_last_save == "published" && published? && !home?
        return unless saved_change_to_slug? || saved_change_to_parent_id?

        old_parent_slug = parent_id_before_last_save && self.class.where(id: parent_id_before_last_save).pick(:slug)
        old_slug = slug_before_last_save
        old_path = [old_parent_slug, old_slug].compact.join("/")
        Redirect.record("/#{old_path}", url_path) unless old_path == path
        return unless saved_change_to_slug?

        children.published.find_each do |child|
          Redirect.record("/#{old_slug}/#{child.slug}", child.url_path)
        end
      end

      def parent_is_allowed
        return if parent_id.blank?

        if parent_id == id
          errors.add(:parent_id, "cannot be the page itself")
        elsif parent.nil?
          errors.add(:parent_id, "was not found")
        elsif parent.parent_id.present?
          errors.add(:parent_id, "must be a top-level page. Pages go two levels deep")
        end
        errors.add(:parent_id, "cannot be set on a page that has its own sub-pages") if persisted? && children.exists?
        errors.add(:parent_id, "cannot be set on the home page") if home?
      end
    end
  end
end
