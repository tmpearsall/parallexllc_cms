# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Product < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      has_many :variants, dependent: :destroy
      has_many_attached :photos

      validates :name, presence: true
      validates :base_price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

      scope :active, -> { where(active: true) }
    end
  end
end
