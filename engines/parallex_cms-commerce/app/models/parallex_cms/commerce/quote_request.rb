# frozen_string_literal: true

require "uri"

module ParallexCms
  module Commerce
    # A buyer asking "what would this cost?" for a custom or bulk job. Nothing is bought or paid here:
    # the shop owner reads it, replies by email with a price, and tracks where it stands.
    class QuoteRequest < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      # Stored as numbers, so new steps get new numbers and old ones never change.
      enum :status, { received: 0, quoted: 1, won: 2, lost: 3 }, default: :received

      STATUS_LABELS = { "received" => "New", "quoted" => "Quoted", "won" => "Won", "lost" => "Lost" }.freeze

      MAX_QUANTITY = 100_000
      MAX_COLORS = 8

      # Requests still waiting on the owner or on the buyer.
      scope :open_requests, -> { where(status: %i[received quoted]) }

      before_validation :tidy_text

      validates :name, presence: true, length: { maximum: 120 }
      validates :email, presence: true, length: { maximum: 200 },
                        format: { with: URI::MailTo::EMAIL_REGEXP, message: "does not look like an email address" }
      validates :item, presence: { message: "needs a few words about what you want made" }, length: { maximum: 200 }
      validates :organization, length: { maximum: 200 }
      validates :colors, length: { maximum: 200 }
      validates :details, length: { maximum: 4_000 }
      validates :owner_note, length: { maximum: 4_000 }
      validates :quantity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_QUANTITY }, allow_nil: true
      validates :color_count, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_COLORS }, allow_nil: true
      validates :quoted_total_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
      validate :needed_by_not_in_the_past, on: :create

      def status_label
        STATUS_LABELS.fetch(status, status.to_s.humanize)
      end

      # "who is asking", for lists: the organization when there is one.
      def asker
        organization.present? ? "#{name} (#{organization})" : name
      end

      private

      def tidy_text
        %i[name email organization item colors details].each do |field|
          self[field] = self[field].to_s.strip.presence
        end
      end

      def needed_by_not_in_the_past
        errors.add(:needed_by, "is already past") if needed_by && needed_by < Date.current
      end
    end
  end
end
