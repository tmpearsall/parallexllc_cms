# frozen_string_literal: true

module OsparnaCms
  module Posts
    class ApplicationRecord < ActiveRecord::Base
      self.abstract_class = true
    end
  end
end
