# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A place the shop ships to: some countries, or only some states of them. Each zone has its own rates.
    class ShippingZone < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      has_many :rates, class_name: "ParallexCms::Commerce::ShippingRate", foreign_key: :zone_id,
                       inverse_of: :zone, dependent: :destroy

      validates :name, presence: true
      validate :needs_a_country

      before_validation :tidy

      scope :active, -> { where(active: true).order(:position, :id) }

      # Zones exist once the owner sets one up. Until then the shop keeps its old behaviour: no shipping
      # charge, and Stripe asks for the address.
      def self.configured?
        table_exists? && active.exists?
      end

      # The zone for an address. A zone limited to states beats one for the whole country.
      def self.for(country, state = nil)
        country = country.to_s.upcase
        state = state.to_s.upcase
        matches = active.select { |zone| zone.countries.include?(country) }
        matches.find { |zone| zone.states.any? && zone.states.include?(state) } ||
          matches.find { |zone| zone.states.empty? }
      end

      # Rates that fit this order, cheapest first.
      def rates_for(weight_oz:, subtotal_cents:)
        rates.select { |rate| rate.active && rate.fits?(weight_oz: weight_oz, subtotal_cents: subtotal_cents) }
             .sort_by { |rate| [rate.price_for(subtotal_cents), rate.position] }
      end

      # The form types these as "US, CA" and "VA, MD".
      def countries_text = Array(countries).join(", ")
      def states_text = Array(states).join(", ")
      def countries_text=(text)
        self.countries = text.to_s.split(/[\s,;]+/)
      end

      def states_text=(text)
        self.states = text.to_s.split(/[\s,;]+/)
      end

      private

      def tidy
        self.countries = Array(countries).map { |code| code.to_s.strip.upcase }.reject(&:empty?).uniq
        self.states = Array(states).map { |code| code.to_s.strip.upcase }.reject(&:empty?).uniq
      end

      def needs_a_country
        errors.add(:countries, "must have at least one country") if countries.blank?
      end
    end
  end
end
