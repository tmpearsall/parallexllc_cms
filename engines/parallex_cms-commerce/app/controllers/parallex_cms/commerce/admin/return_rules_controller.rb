# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Admin
      # The shop's return rules: written once here, picked on each product.
      class ReturnRulesController < ApplicationController
        self.area = :catalog

        include SimpleRecords

        private

        def model = ReturnRule
        def param_key = :return_rule
        def permitted
          %i[name returns_accepted return_days condition_text defect_days remedy return_shipping_paid_by
             replacement_shipping_paid_by short_text long_text is_default]
        end
        def list_path = admin_return_rules_path
        def scope = ReturnRule.order(:position, :id)
      end
    end
  end
end
