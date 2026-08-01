# frozen_string_literal: true

module OsparnaCms
  module Commerce
    class Order < ApplicationRecord
      self.table_name_prefix = "osparna_cms_commerce_"

      has_many :order_items, dependent: :destroy

      enum :status, { pending: 0, paid: 1, fulfilled: 2, cancelled: 3 }, default: :pending

      validates :customer_email, presence: true
      validates :stripe_checkout_session_id, presence: true, uniqueness: true
    end
  end
end
