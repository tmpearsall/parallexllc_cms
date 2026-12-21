# frozen_string_literal: true

module OsparnaCms
  module Commerce
    # Money given back on an order. Created by Refunder once Stripe has accepted it.
    class Refund < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      belongs_to :order

      validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }
    end
  end
end
