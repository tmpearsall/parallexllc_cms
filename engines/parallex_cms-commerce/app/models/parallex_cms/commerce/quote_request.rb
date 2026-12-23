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
      # The most colors a quote may ask for unless the owner has set another number in Settings.
      MAX_COLORS = 8

      # What the public form may fill in, and what a link from a product page may fill in ahead of time.
      FIELDS = %i[name email phone organization item quantity color_count colors material product_id needed_by details].freeze
      PREFILL = %i[item quantity color_count colors material product_id].freeze

      def self.max_colors
        ShopSetting.quote_max_colors
      end

      # Only the columns this shop has, so a shop that has not run the upgrade still works.
      def self.fields_for(list)
        list.select { |field| column_names.include?(field.to_s) }
      end

      # Requests still waiting on the owner or on the buyer.
      scope :open_requests, -> { where(status: %i[received quoted]) }

      belongs_to :product, class_name: "ParallexCms::Commerce::Product", optional: true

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
      validates :color_count, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: ->(_record) { ShopSetting.quote_max_colors } }, allow_nil: true
      validates :quoted_total_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
      validate :needed_by_not_in_the_past, on: :create
      validate :phone_can_be_called, on: :create
      validates :material, length: { maximum: 60 }, if: -> { has_attribute?(:material) }

      def status_label
        STATUS_LABELS.fetch(status, status.to_s.humanize)
      end

      # "who is asking", for lists: the organization when there is one.
      def asker
        organization.present? ? "#{name} (#{organization})" : name
      end

      private

      def tidy_text
        %i[name email phone organization item colors material details].each do |field|
          self[field] = self[field].to_s.strip.presence if has_attribute?(field)
        end
      end

      # A quote is a conversation, so the owner needs a number to call. Older requests have none and stay valid.
      def phone_can_be_called
        return unless has_attribute?(:phone)

        if phone.blank?
          errors.add(:phone, "is needed, so we can reach you about the quote") if ShopSetting.quote_phone_required?
        elsif !phone.to_s.count("0-9").between?(7, 15) || phone.to_s.length > 40
          errors.add(:phone, "does not look like a phone number")
        end
      end

      def needed_by_not_in_the_past
        errors.add(:needed_by, "is already past") if needed_by && needed_by < Date.current
      end
    end
  end
end
