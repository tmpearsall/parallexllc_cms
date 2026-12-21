# frozen_string_literal: true

module ParallexCms
  module Booking
    class AppointmentsController < ApplicationController
      def new
        @services = Service.active.order(:name)
      end

      def create
        service = Service.active.find(appointment_params[:service_id])
        starts_at = Time.zone.parse(appointment_params[:starts_at])
        appointment = service.appointments.new(
          appointment_params.except(:starts_at).merge(
            starts_at: starts_at,
            ends_at: starts_at + service.duration_minutes.minutes
          )
        )

        if appointment.save
          render json: { id: appointment.id, starts_at: appointment.starts_at.iso8601 }
        else
          render json: { error: appointment.errors.full_messages.join(", ") }, status: :unprocessable_entity
        end
      end

      private

      def appointment_params
        params.require(:appointment).permit(:service_id, :customer_name, :customer_email, :customer_phone, :starts_at, :notes)
      end
    end
  end
end
