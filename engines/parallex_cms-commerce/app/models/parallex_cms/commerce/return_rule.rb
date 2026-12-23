# frozen_string_literal: true

module ParallexCms
  module Commerce
    # What the shop promises about sending an item back, written once and picked on each product. A shop
    # can have one rule ("Final sale") or several ("Custom: final sale", "Off the shelf: 30 days").
    # Leave the wording empty and a plain sentence is written from the terms.
    class ReturnRule < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      REMEDIES = { "replacement" => "replace it", "refund" => "refund it", "either" => "replace or refund it" }.freeze
      PAYERS = { "buyer" => "The buyer pays", "shop" => "The shop pays" }.freeze

      has_many :products, dependent: :nullify

      validates :name, presence: true, length: { maximum: 80 }, uniqueness: { case_sensitive: false }
      validates :return_days, presence: { message: "is needed when returns are accepted" }, if: :returns_accepted
      validates :return_days, :defect_days, numericality: { only_integer: true, greater_than: 0, allow_nil: true }
      validates :remedy, inclusion: { in: REMEDIES.keys }
      validates :return_shipping_paid_by, :replacement_shipping_paid_by, inclusion: { in: PAYERS.keys }
      validates :short_text, length: { maximum: 300 }
      validates :long_text, length: { maximum: 5000 }

      after_save :make_only_default, if: :is_default

      # The rule a product uses when none is picked on it: the one marked as the shop's, else the first.
      def self.default_rule
        return nil unless table_exists?

        find_by(is_default: true) || order(:position, :id).first
      end

      # The one line buyers see on the product page, in the cart and on the receipt.
      def summary
        short_text.presence || written_summary
      end

      # The wording on the policy page: the owner's full text, else the summary.
      def policy_text
        long_text.presence || written_summary
      end

      private

      def make_only_default
        self.class.where.not(id: id).where(is_default: true).update_all(is_default: false)
      end

      def days(count)
        "#{count} #{count == 1 ? 'day' : 'days'}"
      end

      def written_summary
        parts = []
        if returns_accepted
          returns = "Returns accepted within #{days(return_days)} of delivery"
          returns += ", #{condition_text.strip}" if condition_text.present?
          parts << "#{returns}."
          parts << (return_shipping_paid_by == "shop" ? "We pay the return shipping." : "You pay the return shipping.")
        else
          parts << "Final sale. No returns."
        end
        parts << defect_sentence if defect_days
        parts.compact.join(" ")
      end

      def defect_sentence
        sentence = "If an item arrives defective, tell us within #{days(defect_days)} of delivery and we will #{REMEDIES.fetch(remedy)}."
        return sentence if remedy == "refund"

        sentence + (replacement_shipping_paid_by == "shop" ? " We pay the shipping on the replacement." : " You pay the shipping on the replacement.")
      end
    end
  end
end
