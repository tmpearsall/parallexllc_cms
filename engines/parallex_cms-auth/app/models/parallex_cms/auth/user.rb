# frozen_string_literal: true

module ParallexCms
  module Auth
    class User < ApplicationRecord
      self.table_name_prefix = "parallex_cms_auth_"

      has_secure_password
      has_many :sessions, dependent: :destroy, class_name: "ParallexCms::Auth::Session"

      normalizes :email_address, with: ->(e) { e.strip.downcase }

      # What each kind of account may open. An owner may open everything, including this team list.
      ROLES = {
        "owner" => "Super admin",
        "admin" => "Admin",
        "editor" => "Editor"
      }.freeze

      ROLE_NOTES = {
        "owner" => "Controls everything, including the site's design (pages and blog), shop settings, shipping and tax, and who has an account.",
        "admin" => "Catalog and customer support: products, photos, imports and box sizes; orders, shipping labels, refunds, discount codes, reviews, quote requests and phone orders. Cannot change the design, shop settings, or shipping and tax rules.",
        "editor" => "Pages and the blog only."
      }.freeze

      AREAS = {
        "admin" => %w[catalog support],
        "editor" => %w[pages posts]
      }.freeze

      validates :role, inclusion: { in: ROLES.keys }
      validates :email_address, presence: true, uniqueness: true

      def owner? = role == "owner"
      alias_method :super_admin?, :owner?

      def role_name = ROLES.fetch(role, role.to_s.humanize)

      def can?(area)
        owner? || AREAS.fetch(role, []).include?(area.to_s)
      end

      # An invitation link lasts a week (a reset link lasts 15 minutes). Setting a password
      # changes the digest, so the link stops working once it has been used.
      generates_token_for :invitation, expires_in: 7.days do
        password_digest.last(10)
      end

      def self.owners_count = where(role: "owner").count

      # Token embeds the last 10 chars of the current password_digest -- changing the
      # password changes the digest, which invalidates any reset link issued before the
      # change, without a separate token/expiry column to manage.
      generates_token_for :password_reset, expires_in: 15.minutes do
        password_digest.last(10)
      end
    end
  end
end
