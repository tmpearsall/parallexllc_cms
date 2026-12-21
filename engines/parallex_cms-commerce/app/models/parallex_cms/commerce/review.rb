# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A shopper's rating. Nothing shows on the product page until the owner approves it.
    class Review < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      STATUSES = %w[pending approved rejected].freeze
      EMAIL_FORMAT = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

      belongs_to :product

      validates :name, presence: true, length: { maximum: 80 }
      validates :rating, inclusion: { in: 1..5, message: "must be from 1 to 5 stars" }
      validates :body, length: { maximum: 2000 }
      validates :status, inclusion: { in: STATUSES }
      validates :email, format: { with: EMAIL_FORMAT, allow_blank: true }

      before_validation { self.email = email.to_s.strip.downcase.presence }
      before_create :check_verified

      scope :approved, -> { where(status: "approved").order(created_at: :desc) }
      scope :pending, -> { where(status: "pending").order(:created_at) }

      def self.average_rating
        approved.average(:rating)&.to_f&.round(1)
      end

      def self.recent_first
        order(created_at: :desc)
      end

      private

      # The email matches a paid order that contains this product.
      def check_verified
        return if email.blank?

        self.verified = Order.where.not(status: Order.statuses[:pending])
                             .where.not(status: Order.statuses[:cancelled])
                             .for_email(email)
                             .joins(:order_items)
                             .where(order_items: { product_id: product_id }).exists?
      end
    end
  end
end
