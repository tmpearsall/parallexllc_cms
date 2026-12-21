# frozen_string_literal: true

module ParallexCms
  module Commerce
    class CartItem < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      belongs_to :cart
      belongs_to :variant

      validates :quantity, numericality: { only_integer: true, greater_than: 0 }
      validate :product_can_be_bought
      validate :personalization_matches_product
      validate :quantity_in_stock

      include PersonalizationSummary

      before_validation :snapshot_unit_price, on: :create
      before_validation :keep_only_the_products_picks
      after_save { cart.record_activity }
      after_destroy { cart.record_activity }

      private

      def snapshot_unit_price
        self.unit_price_cents ||= variant.effective_price_cents
      end

      # The buyer's picks are kept only for the lists this product has, so nothing else can be slipped in.
      def keep_only_the_products_picks
        return unless has_attribute?(:personalization_choices)

        lists = variant&.product&.personalization_choice_lists || []
        picks = (personalization_choices || {}).to_h.transform_values { |value| value.to_s.strip }
        self.personalization_choices = picks.slice(*lists.map { |list| list["name"] }).reject { |_, value| value.empty? }
      end

      def product_can_be_bought
        errors.add(:base, "This item is sold on another website.") if variant && !variant.product.purchasable?
      end

      def personalization_matches_product
        product = variant&.product
        return unless product

        case product.personalization
        when "text"
          errors.add(:personalization_text, "can't be blank for this product") if personalization_text.blank?
        when "choices"
          product.personalization_choice_lists.each do |list|
            pick = personalization_answers[list["name"]]
            if pick.blank?
              errors.add(:base, "Choose #{list['name']}.")
            elsif !Array(list["values"]).include?(pick)
              errors.add(:base, "#{list['name']} must be one of the choices offered.")
            end
          end
        end
      end

      def quantity_in_stock
        return unless variant && quantity

        errors.add(:quantity, "exceeds available stock") unless variant.in_stock?(quantity)
      end
    end
  end
end
