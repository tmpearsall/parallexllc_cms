# frozen_string_literal: true

module ParallexCms
  module Booking
    class ServicesController < ApplicationController
      def index
        render json: Service.active.select(:id, :name, :duration_minutes, :description)
      end
    end
  end
end
