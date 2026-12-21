# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Sales tax for a country, or a state inside it. basis_points: 650 means 6.5 percent.
    class TaxRate < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      validates :name, :country, presence: true
      validates :basis_points, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than_or_equal_to: 10_000 }

      before_validation do
        self.country = country.to_s.strip.upcase
        self.state = state.to_s.strip.upcase.presence
      end

      scope :active, -> { where(active: true) }

      def self.configured?
        table_exists? && active.exists?
      end

      # A rate for the buyer's state beats the country's.
      def self.for(country, state = nil)
        rates = active.where(country: country.to_s.upcase)
        rates.find_by(state: state.to_s.upcase.presence) || rates.find_by(state: nil)
      end

      def percent
        basis_points / 100.0
      end

      # The form shows 6.5, the database keeps 650.
      def percent_text = format("%g", percent)

      def percent_text=(text)
        number = Float(text.to_s.delete("%").strip, exception: false)
        self.basis_points = number ? (number * 100).round : -1
      end

      def tax_on(cents)
        (cents * basis_points / 10_000.0).round
      end
    end
  end
end
