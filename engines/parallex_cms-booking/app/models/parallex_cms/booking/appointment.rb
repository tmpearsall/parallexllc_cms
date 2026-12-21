# frozen_string_literal: true

module ParallexCms
  module Booking
    class Appointment < ApplicationRecord
      self.table_name_prefix = "parallex_cms_booking_"

      belongs_to :service

      enum :status, { pending: 0, confirmed: 1, cancelled: 2 }, default: :pending

      validates :customer_name, :customer_email, presence: true
      validates :starts_at, :ends_at, presence: true
      validate :no_overlap, on: :create

      scope :active, -> { where.not(status: :cancelled) }

      private

      # The single-resource guarantee: two active appointments can never share any
      # part of the calendar, regardless of which service booked them.
      def no_overlap
        return if starts_at.blank? || ends_at.blank?

        overlapping = Appointment.active.where("starts_at < ? AND ends_at > ?", ends_at, starts_at)
        errors.add(:starts_at, "overlaps an existing appointment") if overlapping.exists?
      end
    end
  end
end
