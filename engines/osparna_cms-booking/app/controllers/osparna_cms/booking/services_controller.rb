# frozen_string_literal: true

module OsparnaCms
  module Booking
    class ServicesController < ApplicationController
      def index
        render json: Service.active.select(:id, :name, :duration_minutes, :description)
      end
    end
  end
end
