# frozen_string_literal: true

module ParallexCms
  module Commerce
    # One buyable combination of a product's options. The options are the shop's own words, not a
    # fixed set: {"Color" => "Black", "Length" => "14 in"} for a wig, {"Material" => "PETG"} for a
    # print, or nothing at all for a product with only one way to buy it.
    class Variant < ApplicationRecord
      self.table_name_prefix = "parallex_cms_commerce_"

      MAX_OPTIONS = 3
      OPTION_FIELDS = (1..MAX_OPTIONS).flat_map { |i| [:"option#{i}_name", :"option#{i}_value"] }.freeze

      belongs_to :product

      before_validation :apply_option_fields
      validate :options_have_names
      validates :stock_quantity, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

      # Blank means "use the product's price".
      def price_dollars
        price_cents && format("%.2f", price_cents / 100.0)
      end

      def price_dollars=(value)
        self.price_cents = value.to_s.strip.empty? ? nil : ParallexCms::Commerce.dollars_to_cents(value)
      end

      def effective_price_cents
        price_cents || product.base_price_cents
      end

      # What the buyer sees: the values, in order ("Black / 14 in").
      def label
        (options || {}).values.map(&:to_s).reject(&:empty?).join(" / ").presence
      end

      # Form fields for the first MAX_OPTIONS options: option1_name, option1_value, and so on.
      (1..MAX_OPTIONS).each do |i|
        define_method(:"option#{i}_name") { pending_option(i, 0) { (options || {}).keys[i - 1] } }
        define_method(:"option#{i}_value") { pending_option(i, 1) { (options || {}).values[i - 1] } }
        define_method(:"option#{i}_name=") { |v| (@pending_options ||= {})[[i, 0]] = v.to_s.strip }
        define_method(:"option#{i}_value=") { |v| (@pending_options ||= {})[[i, 1]] = v.to_s.strip }
      end

      def in_stock?(quantity = 1)
        return true if product&.made_to_order

        stock_quantity >= quantity
      end

      private

      def pending_option(index, part)
        return @pending_options[[index, part]] if @pending_options&.key?([index, part])

        yield
      end

      # Rebuilds options from the form fields when any were sent. Fields not sent keep what is stored.
      def apply_option_fields
        return unless @pending_options

        rebuilt = {}
        (1..MAX_OPTIONS).each do |i|
          name = option_name_at(i)
          value = option_value_at(i)
          next if value.to_s.empty? && name.to_s.empty?

          @unnamed_option = true if name.to_s.empty?
          rebuilt[name.to_s] = value.to_s
        end
        self.options = rebuilt
        @pending_options = nil
      end

      def option_name_at(i) = pending_option(i, 0) { (options || {}).keys[i - 1] }
      def option_value_at(i) = pending_option(i, 1) { (options || {}).values[i - 1] }

      def options_have_names
        errors.add(:base, "Give each option a name, such as Color or Length.") if @unnamed_option
      end
    end
  end
end
