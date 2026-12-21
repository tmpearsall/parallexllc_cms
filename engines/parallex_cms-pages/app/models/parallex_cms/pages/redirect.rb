# frozen_string_literal: true

module ParallexCms
  module Pages
    # "Anyone who asks for the old address is sent to the new one" (HTTP 301, so search engines move the page
    # and keep its ranking). Made by hand, or by itself when a published page's address changes.
    class Redirect < ApplicationRecord
      self.table_name_prefix = "parallex_cms_pages_"
      self.table_name = "parallex_cms_pages_redirects"

      before_validation :tidy

      validates :from_path, presence: true, uniqueness: true,
        format: { with: %r{\A/[^\s?#]*\z}, message: "must start with / and have no spaces, ? or #" }
      validates :to_path, presence: true,
        format: { with: %r{\A(/[^\s]*|https?://[^\s]+)\z}, message: "must be an address on this site (starting with /) or a full web address" }
      validate :goes_somewhere_else
      validate :not_the_home_page

      # Sends `from` to `to` for good. Redirects that already pointed at `from` are re-pointed at `to`
      # (no chains), and one that pointed back at `from` is dropped (a page moved back where it was).
      def self.record(from, to)
        from = normalize(from)
        to = normalize(to)
        return if from == to || from == "/"

        transaction do
          where(from_path: to).delete_all
          where(to_path: from).update_all(to_path: to, updated_at: Time.current)
          find_or_initialize_by(from_path: from).update!(to_path: to)
        end
      end

      def self.normalize(path)
        text = path.to_s.strip
        return text if text.match?(%r{\Ahttps?://}i)

        text = "/#{text}" unless text.start_with?("/")
        text.length > 1 ? text.chomp("/") : text
      end

      # The place to send a visitor who asked for `path`, or nil.
      def self.target_for(path)
        find_by(from_path: normalize(path))&.to_path
      end

      private

      def tidy
        self.from_path = self.class.normalize(from_path) if from_path.present?
        # The destination is kept as typed (apart from spaces and a trailing slash) so that something like
        # "javascript:..." is refused instead of being turned into a path.
        self.to_path = to_path.to_s.strip.then { |text| text.length > 1 && text.start_with?("/") ? text.chomp("/") : text }
      end

      def goes_somewhere_else
        errors.add(:to_path, "must be different from the old address") if from_path.present? && from_path == to_path
      end

      def not_the_home_page
        errors.add(:from_path, "cannot be the home page") if from_path == "/"
      end
    end
  end
end
