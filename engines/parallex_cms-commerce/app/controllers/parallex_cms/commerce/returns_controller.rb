# frozen_string_literal: true

module ParallexCms
  module Commerce
    # The returns page: every rule the shop has, in its own words, and which products use each.
    class ReturnsController < ApplicationController
      def show
        @rules = ReturnRule.table_exists? ? ReturnRule.order(:position, :id).to_a : []
        @default = ReturnRule.default_rule
        @products_by_rule = Product.active.order(:name).group_by(&:effective_return_rule)
      end
    end
  end
end
