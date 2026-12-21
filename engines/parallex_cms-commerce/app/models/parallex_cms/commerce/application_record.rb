# frozen_string_literal: true

module ParallexCms
  module Commerce
    class ApplicationRecord < ActiveRecord::Base
      self.abstract_class = true
    end
  end
end
