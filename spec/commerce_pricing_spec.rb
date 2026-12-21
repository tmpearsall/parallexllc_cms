# frozen_string_literal: true

require "spec_helper"
require_relative "support/commerce_db"

RSpec.describe OsparnaCms::Commerce::Pricing do
  let(:commerce) { OsparnaCms::Commerce }
  let(:product) { commerce::Product.create!(name: "Wig", base_price_cents: 10_000, weight_oz: 12) }
  let(:variant) { commerce::Variant.create!(product: product, sku: "W1", stock_quantity: 10) }
  let(:cart) { commerce::Cart.create! }

  before { cart.cart_items.create!(variant: variant, quantity: 2) }

  def price(**args) = described_class.new(cart, **args).call

  it "charges nothing extra when no zones or tax are set up" do
    result = price(country: "US", state: "VA")
    expect([result.subtotal_cents, result.shipping_cents, result.tax_cents, result.total_cents]).to eq [20_000, 0, 0, 20_000]
    expect(result.shipping_options).to eq []
  end

  context "with a zone and rates" do
    let!(:zone) { commerce::ShippingZone.create!(name: "US", countries: ["us"]) }
    let!(:flat) { zone.rates.create!(name: "Flat", amount_cents: 800, free_over_cents: 25_000) }
    let!(:heavy) { zone.rates.create!(name: "Heavy", amount_cents: 2000, min_weight_oz: 40) }

    it "offers rates that fit the weight, and picks the cheapest" do
      result = price(country: "US", state: "VA")
      expect(result.shipping_options.map(&:name)).to eq ["Flat"]
      expect(result.shipping_cents).to eq 800
      expect(result.weight_oz).to eq 24
    end

    it "makes shipping free over the limit" do
      cart.cart_items.first.update!(quantity: 3)
      expect(price(country: "US").shipping_cents).to eq 0
    end

    it "says when nothing ships to the address" do
      result = price(country: "FR")
      expect(result.unshippable).to be true
      expect(result.shipping_cents).to eq 0
    end

    it "lets a state zone beat the country zone" do
      ak = commerce::ShippingZone.create!(name: "Alaska", countries: ["US"], states: ["ak"])
      ak.rates.create!(name: "Far north", amount_cents: 3000)
      expect(price(country: "US", state: "AK").shipping_cents).to eq 3000
      expect(price(country: "US", state: "VA").shipping_cents).to eq 800
    end

    it "uses the rate the buyer picked" do
      other = zone.rates.create!(name: "Express", amount_cents: 2500)
      expect(price(country: "US", rate_id: other.id).shipping_cents).to eq 2500
    end

    it "skips shipping for digital products" do
      product.update!(product_type: "digital")
      result = price(country: "US")
      expect(result.needs_shipping).to be false
      expect(result.shipping_cents).to eq 0
    end
  end

  context "with tax" do
    before do
      commerce::TaxRate.create!(name: "US", country: "US", basis_points: 500)
      commerce::TaxRate.create!(name: "Virginia", country: "US", state: "va", basis_points: 600)
    end

    it "uses the state rate over the country rate" do
      expect(price(country: "US", state: "VA").tax_cents).to eq 1200
      expect(price(country: "US", state: "TX").tax_cents).to eq 1000
    end

    it "skips products marked not taxable" do
      product.update!(taxable: false)
      expect(price(country: "US", state: "VA").tax_cents).to eq 0
    end
  end

  context "with a coupon" do
    it "takes a percent off and tax follows the lower amount" do
      commerce::Coupon.create!(code: "tenoff", value: 1000)
      commerce::TaxRate.create!(name: "US", country: "US", basis_points: 1000)
      result = price(country: "US", coupon_code: " TEN off ")
      expect([result.discount_cents, result.tax_cents, result.total_cents]).to eq [2000, 1800, 19_800]
    end

    it "explains a coupon that can't be used" do
      commerce::Coupon.create!(code: "BIG", kind: "fixed", value: 500, min_subtotal_cents: 90_000)
      expect(price(coupon_code: "BIG").coupon_problem).to match(/at least \$900.00/)
      expect(price(coupon_code: "NOPE").coupon_problem).to match(/isn't valid/)
      expect(price(coupon_code: "BIG").discount_cents).to eq 0
    end

    it "gives free shipping" do
      zone = commerce::ShippingZone.create!(name: "US", countries: ["US"])
      zone.rates.create!(name: "Flat", amount_cents: 800)
      commerce::Coupon.create!(code: "SHIPFREE", value: 0, free_shipping: true)
      expect(price(country: "US", coupon_code: "shipfree").shipping_cents).to eq 0
    end

    it "never takes off more than the order" do
      commerce::Coupon.create!(code: "HUGE", kind: "fixed", value: 99_999)
      expect(price(coupon_code: "HUGE").total_cents).to eq 0
    end

    it "refuses expired and used-up codes" do
      commerce::Coupon.create!(code: "OLD", value: 500, ends_at: 1.day.ago)
      used = commerce::Coupon.create!(code: "ONCE", value: 500, max_uses: 1)
      used.use!
      expect(price(coupon_code: "OLD").coupon_problem).to match(/expired/)
      expect(price(coupon_code: "ONCE").coupon_problem).to match(/used up/)
    end
  end
end

RSpec.describe "commerce store models" do
  let(:commerce) { OsparnaCms::Commerce }

  it "builds categories from a path and allows only one level of sub-groups" do
    short = commerce::Category.from_path("Wigs > Short wigs")
    expect(short.path_name).to eq "Wigs > Short wigs"
    expect(commerce::Category.from_path("Wigs").children).to eq [short]
    deeper = commerce::Category.new(name: "Pixie", parent: short)
    expect(deeper).not_to be_valid
  end

  it "keeps reviews pending, and marks buyers verified" do
    product = commerce::Product.create!(name: "Wig", base_price_cents: 100)
    variant = commerce::Variant.create!(product: product, sku: "W", stock_quantity: 1)
    order = commerce::Order.create!(customer_email: "Pat@Example.test", status: :paid, stripe_checkout_session_id: "cs_1", total_cents: 100)
    order.order_items.create!(product_id: product.id, product_name: "Wig", variant_label: "x", quantity: 1, unit_price_cents: 100)
    mine = product.reviews.create!(name: "Pat", email: "pat@example.test", rating: 5, body: "Lovely")
    other = product.reviews.create!(name: "Sam", email: "sam@example.test", rating: 3)
    expect([mine.status, mine.verified, other.verified]).to eq ["pending", true, false]
    expect(product.reviews.create(name: "X", rating: 9)).not_to be_valid
    mine.update!(status: "approved")
    expect(product.reviews.approved.to_a).to eq [mine]
    expect(variant).to be_persisted
  end
end
