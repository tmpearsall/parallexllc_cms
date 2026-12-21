# frozen_string_literal: true

module ParallexCms
  module Booking
    class ApplicationRecord < ActiveRecord::Base
      self.abstract_class = true
    end
  end
end
