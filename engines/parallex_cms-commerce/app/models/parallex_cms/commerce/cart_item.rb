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

      MATERIAL = "Material"

      before_validation :snapshot_unit_price, on: :create
      before_validation :keep_only_the_products_picks
      after_save { cart.record_activity }
      after_destroy { cart.record_activity }

      # What the buyer chose to have it made in, when the product offers more than one.
      def material
        personalization_answers[MATERIAL].presence
      end

      # Picks the shop has to order in. These cannot go in the cart: they become a quote.
      def special_order_picks
        product = variant&.product
        return [] unless product

        product.special_order_picks(personalization_answers, product.material_for(personalization_answers[MATERIAL]))
      end

      private

      def snapshot_unit_price
        self.unit_price_cents ||= variant.effective_price_cents
      end

      # The buyer's picks are kept only for the lists this product has, so nothing else can be slipped in.
      def keep_only_the_products_picks
        return unless has_attribute?(:personalization_choices)

        product = variant&.product
        picks = (personalization_choices || {}).to_h.transform_values { |value| value.to_s.strip }
        # A product with one material records it without asking.
        material = product&.material_for(picks[MATERIAL])
        picks[MATERIAL] = material if material
        lists = product&.personalization_choice_lists(material: material) || []
        names = lists.map { |list| list["name"] }
        names << MATERIAL if product&.offers_materials?
        self.personalization_choices = picks.slice(*names).reject { |_, value| value.empty? }
      end

      def product_can_be_bought
        errors.add(:base, "This item is sold on another website.") if variant && !variant.product.purchasable?
      end

      def personalization_matches_product
        product = variant&.product
        return unless product

        if %w[text both].include?(product.personalization) && personalization_text.blank?
          errors.add(:personalization_text, "can't be blank for this product")
        end
        if product.offers_materials?
          pick = personalization_answers[MATERIAL]
          if pick.blank?
            errors.add(:base, "Choose #{MATERIAL}.")
          elsif product.material_names.exclude?(pick)
            errors.add(:base, "#{MATERIAL} must be one of the choices offered.")
          end
        end
        product.personalization_choice_lists(material: product.material_for(personalization_answers[MATERIAL])).each do |list|
          pick = personalization_answers[list["name"]]
          if pick.blank?
            errors.add(:base, "Choose #{list['name']}.")
          elsif !Array(list["values"]).include?(pick)
            errors.add(:base, "#{list['name']} must be one of the choices offered.")
          end
        end
        if special_order_picks.any?
          errors.add(:base, "#{special_order_picks.to_sentence} is a special order. Please request a quote.")
        end
      end

      def quantity_in_stock
        return unless variant && quantity

        errors.add(:quantity, "exceeds available stock") unless variant.in_stock?(quantity)
      end
    end
  end
end
