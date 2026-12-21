# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Works out what a cart costs: goods, shipping, tax and any coupon. One place, so the cart page,
    # Stripe and the saved order all show the same numbers.
    #
    #   Pricing.new(cart, country: "US", state: "VA", rate_id: 3, coupon_code: "WELCOME").call
    class Pricing
      Result = Struct.new(:subtotal_cents, :shipping_cents, :tax_cents, :discount_cents, :total_cents,
                          :shipping_options, :shipping_rate, :coupon, :coupon_problem, :tax_rate,
                          :needs_shipping, :unshippable, :weight_oz, keyword_init: true) do
        def shipping_label
          shipping_rate&.name
        end
      end

      def initialize(cart, country: nil, state: nil, rate_id: nil, coupon_code: nil)
        @cart = cart
        @country = country.to_s.upcase.presence
        @state = state.to_s.upcase.presence
        @rate_id = rate_id
        @coupon_code = coupon_code
      end

      def call
        lines = @cart.cart_items.includes(variant: :product).to_a
        subtotal = lines.sum { |item| item.unit_price_cents * item.quantity }
        shippable = lines.select { |item| physical?(item) }
        weight = shippable.sum { |item| (weight_of(item) || 0) * item.quantity }.to_f

        coupon, problem = find_coupon(subtotal)
        discount = coupon && !problem ? coupon.discount_for(subtotal) : 0

        options, unshippable = shipping_options(shippable, weight, subtotal - discount)
        rate = options.find { |option| option.id == @rate_id.to_i } || options.first
        shipping = shippable.empty? || rate.nil? ? 0 : rate.price_for(subtotal - discount)
        shipping = 0 if coupon && !problem && coupon.free_shipping

        tax_rate = tax_rate_for_address
        tax = tax_rate ? tax_for(tax_rate, lines, subtotal, discount, shipping) : 0

        Result.new(subtotal_cents: subtotal, shipping_cents: shipping, tax_cents: tax, discount_cents: discount,
                   total_cents: subtotal - discount + shipping + tax, shipping_options: options,
                   shipping_rate: shippable.empty? ? nil : rate, coupon: coupon && !problem ? coupon : nil,
                   coupon_problem: problem, tax_rate: tax_rate, needs_shipping: shippable.any?,
                   unshippable: unshippable, weight_oz: weight)
      end

      private

      def physical?(item)
        product = item.variant.product
        !product.respond_to?(:product_type) || product.product_type == "physical"
      end

      def weight_of(item)
        product = item.variant.product
        product.shipping_weight_oz if product.respond_to?(:shipping_weight_oz)
      end

      def find_coupon(subtotal)
        return [nil, nil] if @coupon_code.to_s.strip.empty?

        coupon = Coupon.lookup(@coupon_code)
        return [nil, "That code isn't valid."] unless coupon

        [coupon, coupon.problem(subtotal)]
      end

      # [rates, unshippable]. With no zones set up there is nothing to charge and nothing to refuse.
      def shipping_options(shippable, weight, subtotal)
        return [[], false] if shippable.empty? || !ShippingZone.configured?
        return [[], false] unless @country

        zone = ShippingZone.for(@country, @state)
        return [[], true] unless zone

        rates = zone.rates_for(weight_oz: weight, subtotal_cents: subtotal)
        [rates, rates.empty?]
      end

      def tax_rate_for_address
        return nil unless @country && TaxRate.configured?

        TaxRate.for(@country, @state)
      end

      # Tax on the taxable goods after their share of the discount, and on shipping when the rate says so.
      def tax_for(rate, lines, subtotal, discount, shipping)
        taxable = lines.sum do |item|
          product = item.variant.product
          taxed = !product.respond_to?(:taxable) || product.taxable
          taxed ? item.unit_price_cents * item.quantity : 0
        end
        share = subtotal.positive? ? (discount * taxable / subtotal.to_f).round : 0
        base = taxable - share
        base += shipping if rate.applies_to_shipping
        rate.tax_on([base, 0].max)
      end
    end
  end
end
