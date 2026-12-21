# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      class TaxRatesController < ApplicationController
        include SimpleRecords

        private

        def model = TaxRate
        def param_key = :tax_rate
        def permitted = %i[name country state percent_text applies_to_shipping active]
        def list_path = admin_tax_rates_path
      end
    end
  end
end
