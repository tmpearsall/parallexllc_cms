# frozen_string_literal: true

module OsparnaCms
  module Pages
    # One static page: About, Contact, Returns. The body is HTML written in the admin editor and
    # sanitized when shown. A page is public only when it is published. One published page can be the
    # home page, and any page can appear in the menu.
    class Page < ApplicationRecord
      self.table_name_prefix = "osparna_cms_pages_"

      STATUSES = %w[draft published].freeze
      # Paths other parts of the site answer, so a page cannot take them.
      RESERVED_SLUGS = %w[manage admin shop blog book try-on up assets rails session sessions account cart checkout feed].freeze

      before_validation :fill_slug
      before_save :make_only_home, if: :home?

      validates :title, presence: true
      validates :slug, presence: true, uniqueness: true,
        format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, message: "can use only lowercase letters, numbers and dashes" },
        exclusion: { in: RESERVED_SLUGS, message: "is used by another part of the site" }
      validates :status, inclusion: { in: STATUSES }

      scope :published, -> { where(status: "published") }
      scope :in_menu, -> { published.where(show_in_menu: true).order(:position, :id) }

      def self.home_page
        published.find_by(home: true)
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

      def to_param
        slug
      end

      private

      def fill_slug
        self.slug = title.to_s.parameterize if slug.blank?
        self.slug = slug.to_s.strip.downcase
      end

      def make_only_home
        self.class.where(home: true).where.not(id: id).update_all(home: false)
      end
    end
  end
end
