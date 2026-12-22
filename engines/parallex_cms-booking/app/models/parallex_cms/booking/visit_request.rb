# frozen_string_literal: true

require "uri"

module ParallexCms
  module Booking
    # Someone asking the shop to call them and set up a visit (a fitting, a consultation). Nothing is booked
    # or paid here: the owner calls back, agrees a time by phone, and tracks where it stands.
    class VisitRequest < ApplicationRecord
      self.table_name_prefix = "parallex_cms_booking_"

      # Stored as numbers, so new steps get new numbers and old ones never change.
      enum :status, { received: 0, called: 1, booked: 2, done: 3, cancelled: 4 }, default: :received

      STATUS_LABELS = { "received" => "New", "called" => "Called back", "booked" => "Visit booked",
                        "done" => "Done", "cancelled" => "Cancelled" }.freeze

      # Still needs the owner, or the visit has not happened yet.
      scope :open_requests, -> { where(status: %i[received called booked]) }

      before_validation :tidy_text

      validates :name, presence: true, length: { maximum: 120 }
      validates :phone, length: { maximum: 40 }
      validates :email, length: { maximum: 200 }, format: { with: URI::MailTo::EMAIL_REGEXP, message: "does not look like an email address" },
                        allow_nil: true
      validates :best_times, length: { maximum: 200 }
      validates :notes, :owner_note, length: { maximum: 4_000 }
      validate :a_way_to_reach_them
      validate :phone_looks_like_a_phone

      def status_label
        STATUS_LABELS.fetch(status, status.to_s.humanize)
      end

      private

      def tidy_text
        %i[name phone email best_times notes].each { |field| self[field] = self[field].to_s.strip.presence }
      end

      def a_way_to_reach_them
        errors.add(:base, "Please give a phone number or an email, so we can reach you") if phone.blank? && email.blank?
      end

      def phone_looks_like_a_phone
        return if phone.blank?

        errors.add(:phone, "needs at least 7 digits") if phone.count("0-9") < 7
      end
    end
  end
end
