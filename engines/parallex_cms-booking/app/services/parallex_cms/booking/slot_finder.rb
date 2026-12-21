# frozen_string_literal: true

module ParallexCms
  module Booking
    # Open hours for the day, minus whatever's already booked, sliced into
    # service.duration_minutes-sized starting times. No staff/resource dimension --
    # this engine schedules exactly one resource, so "available" just means
    # "inside a rule window and not overlapping an active appointment."
    class SlotFinder
      def initialize(service, date)
        @service = service
        @date = date
      end

      def call
        AvailabilityRule.for_day(@date.wday).flat_map { |rule| slots_within(rule) }
      end

      private

      def slots_within(rule)
        window_start = @date.to_time.change(hour: rule.start_time.hour, min: rule.start_time.min)
        window_end = @date.to_time.change(hour: rule.end_time.hour, min: rule.end_time.min)
        duration = @service.duration_minutes.minutes

        slots = []
        cursor = window_start
        while cursor + duration <= window_end
          slots << cursor if free?(cursor, cursor + duration)
          cursor += duration
        end
        slots
      end

      def free?(starts_at, ends_at)
        Appointment.active.where("starts_at < ? AND ends_at > ?", ends_at, starts_at).none?
      end
    end
  end
end
