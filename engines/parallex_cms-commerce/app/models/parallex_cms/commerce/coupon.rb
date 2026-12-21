# frozen_string_literal: true

module ParallexCms
  module Commerce
    # A code the buyer types on the cart: a percent off, an amount off, or free shipping.
    class Coupon < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      KINDS = %w[percent fixed].freeze

      validates :code, presence: true, uniqueness: { case_sensitive: false }
      validates :kind, inclusion: { in: KINDS }
      validates :value, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
      validates :max_uses, numericality: { only_integer: true, greater_than: 0, allow_nil: true }
      validate :percent_is_sensible
      validate :does_something
      validate :dates_in_order

      before_validation { self.code = self.class.normalize(code) }
      before_validation :apply_amount_text

      def self.normalize(code)
        code.to_s.gsub(/\s+/, "").upcase
      end

      def self.lookup(code)
        return nil if normalize(code).empty?

        find_by(code: normalize(code))
      end

      # nil when the buyer can use it now, otherwise a plain sentence saying why not.
      def problem(subtotal_cents, now: Time.current)
        return "That code isn't valid." unless active
        return "That code isn't valid yet." if starts_at && now < starts_at
        return "That code has expired." if ends_at && now > ends_at
        return "That code has been used up." if max_uses && uses_count >= max_uses
        if min_subtotal_cents && subtotal_cents < min_subtotal_cents
          return "That code needs an order of at least #{format('$%.2f', min_subtotal_cents / 100.0)}."
        end

        nil
      end

      def discount_for(subtotal_cents)
        amount = kind == "percent" ? (subtotal_cents * value / 10_000.0).round : value
        [amount, subtotal_cents].min
      end

      # Counted when an order is placed with it. A counter update in SQL so two orders can't both read the same number.
      def use!
        self.class.where(id: id).update_all("uses_count = uses_count + 1")
      end

      # One box on the form: 10 means 10 percent, or 10 dollars, depending on the kind.
      def amount_text
        kind == "percent" ? format("%g", value / 100.0) : format("%.2f", value / 100.0)
      end

      def amount_text=(text)
        @amount_text = text
      end

      def min_subtotal_dollars = min_subtotal_cents && format("%.2f", min_subtotal_cents / 100.0)

      def min_subtotal_dollars=(text)
        self.min_subtotal_cents = text.to_s.strip.empty? ? nil : ParallexCms::Commerce.dollars_to_cents(text)
      end

      private

      def apply_amount_text
        return if @amount_text.nil?

        text = @amount_text.to_s.delete("%$").strip
        self.value = if text.empty?
                       0
                     elsif kind == "percent"
                       (number = Float(text, exception: false)) && number >= 0 ? (number * 100).round : -1
                     else
                       ParallexCms::Commerce.dollars_to_cents(text) || -1
                     end
        @amount_text = nil
      end

      def percent_is_sensible
        errors.add(:value, "can't be more than 100 percent") if kind == "percent" && value.to_i > 10_000
      end

      def does_something
        errors.add(:value, "must be more than zero, unless the code gives free shipping") if value.to_i.zero? && !free_shipping
      end

      def dates_in_order
        errors.add(:ends_at, "must be after the start") if starts_at && ends_at && ends_at < starts_at
      end
    end
  end
end
