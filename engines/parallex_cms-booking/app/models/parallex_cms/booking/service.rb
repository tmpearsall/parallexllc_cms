# frozen_string_literal: true

module ParallexCms
  module Booking
    # A bookable offering -- "In-Person Hair Appointment", "30-Minute Consult",
    # whatever the host site sells time against. Duration drives slot sizing.
    class Service < ApplicationRecord
      self.table_name_prefix = "parallex_cms_booking_"

      has_many :appointments, dependent: :restrict_with_error

      validates :name, presence: true
      validates :duration_minutes, numericality: { only_integer: true, greater_than: 0 }

      scope :active, -> { where(active: true) }
    end
  end
end
