# frozen_string_literal: true

module ParallexCms
  module Posts
    # One blog post. The body is HTML (written in the admin editor) and is sanitized when
    # shown, never trusted as stored. Drafts are invisible to the public; a post shows once
    # it is published AND its published_at is not in the future.
    class Post < ApplicationRecord
      self.table_name_prefix = "parallex_cms_posts_"

      STATUSES = %w[draft published].freeze
      # /blog/admin and /blog/feed are real routes, so a post can't take those slugs.
      RESERVED_SLUGS = %w[admin feed].freeze

      has_one_attached :cover_image

      before_validation :fill_slug

      validates :title, presence: true
      validates :slug, presence: true, uniqueness: true,
        format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, message: "can use only lowercase letters, numbers and dashes" },
        exclusion: { in: RESERVED_SLUGS, message: "is reserved" }
      validates :status, inclusion: { in: STATUSES }

      scope :published, -> { where(status: "published").where("published_at <= ?", Time.current) }
      scope :newest_first, -> { order(Arel.sql("COALESCE(published_at, created_at) DESC")) }

      def published?
        status == "published" && published_at.present? && published_at <= Time.current
      end

      def draft?
        !published?
      end

      def publish!
        update!(status: "published", published_at: published_at || Time.current)
      end

      def unpublish!
        update!(status: "draft")
      end

      def to_param
        slug
      end

      private

      def fill_slug
        self.slug = title.to_s.parameterize if slug.blank?
        self.slug = slug.to_s.strip.downcase
      end
    end
  end
end
