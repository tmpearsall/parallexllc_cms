# frozen_string_literal: true

module ParallexCms
  module Booking
    class AvailabilitiesController < ApplicationController
      def index
        service = Service.active.find(params[:service_id])
        date = Date.parse(params[:date])
        slots = SlotFinder.new(service, date).call
        render json: { slots: slots.map(&:iso8601) }
      rescue ArgumentError, TypeError
        render json: { error: "Invalid date" }, status: :unprocessable_entity
      end
    end
  end
end
