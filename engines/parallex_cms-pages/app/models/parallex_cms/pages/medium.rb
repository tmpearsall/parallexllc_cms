# frozen_string_literal: true

module ParallexCms
  module Pages
    # One picture in the owner's library. Pages and the social-sharing picture use these. SVG is left out on
    # purpose: an SVG can carry script.
    class Medium < ApplicationRecord
      self.table_name_prefix = "parallex_cms_pages_"
      self.table_name = "parallex_cms_pages_media"

      TYPES = %w[image/jpeg image/png image/gif image/webp].freeze
      MAX_BYTES = 10 * 1024 * 1024

      has_one_attached :file

      before_validation :fill_title
      validate :file_is_a_good_picture

      scope :newest_first, -> { order(id: :desc) }

      def label
        title.presence || "Picture #{id}"
      end

      private

      def fill_title
        self.title = file.filename.base.tr("_-", "  ").strip if title.blank? && file.attached?
      end

      def file_is_a_good_picture
        return errors.add(:file, "is missing. Choose a picture") unless file.attached?

        errors.add(:file, "must be a JPEG, PNG, GIF or WebP picture") unless TYPES.include?(file.blob.content_type)
        errors.add(:file, "is larger than 10 MB") if file.blob.byte_size > MAX_BYTES
      end
    end
  end
end
