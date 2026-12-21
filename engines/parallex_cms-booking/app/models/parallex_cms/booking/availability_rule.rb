# frozen_string_literal: true

module ParallexCms
  module Booking
    # A recurring weekly open-hours window for the single resource this engine
    # schedules (one chair, one room, one calendar). "Open Tue-Sat 10:00-18:00" is
    # two or three of these rows, not a table per week -- there's only one resource,
    # so hours don't vary by staff member or location.
    class AvailabilityRule < ApplicationRecord
      self.table_name_prefix = "parallex_cms_booking_"

      DAYS_OF_WEEK = %w[sunday monday tuesday wednesday thursday friday saturday].freeze

      validates :day_of_week, inclusion: { in: 0..6 }
      validates :start_time, :end_time, presence: true
      validate :end_after_start

      scope :for_day, ->(wday) { where(day_of_week: wday) }

      def day_name
        DAYS_OF_WEEK[day_of_week]
      end

      private

      def end_after_start
        return if start_time.blank? || end_time.blank?

        errors.add(:end_time, "must be after start_time") if end_time <= start_time
      end
    end
  end
end
