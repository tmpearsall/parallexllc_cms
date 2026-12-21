# frozen_string_literal: true

module ParallexCms
  module Pages
    class ApplicationRecord < ActiveRecord::Base
      self.abstract_class = true
    end
  end
end
