# frozen_string_literal: true

require "spec_helper"
require_relative "support/commerce_db"

RSpec.describe ParallexCms::Commerce::Pricing do
  let(:commerce) { ParallexCms::Commerce }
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
      product.update!(product_type: "digital", active: false)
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
  let(:commerce) { ParallexCms::Commerce }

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

RSpec.describe ParallexCms::Commerce::PackageProfile do
  let(:commerce) { ParallexCms::Commerce }

  it "describes the box and lends its size and weight to products" do
    box = commerce::PackageProfile.create!(name: "Coaster box", length_in: 6, width_in: 6, height_in: 2.5, weight_oz: 4.5)
    expect(box.label).to eq "Coaster box, 6 x 6 x 2.5 in, 4.5 oz"
    product = commerce::Product.create!(name: "Coaster", base_price_cents: 1500, package_profile: box)
    expect(product.shipping_weight_oz).to eq 4.5
    expect(product.shipping_dimensions).to eq(length_in: 6, width_in: 6, height_in: 2.5)
    product.update!(weight_oz: 6)
    expect(product.shipping_weight_oz).to eq 6
    expect(product.shipping_dimensions[:height_in]).to eq 2.5
  end

  it "needs a unique name and sensible sizes" do
    commerce::PackageProfile.create!(name: "Box")
    expect(commerce::PackageProfile.new(name: "box")).not_to be_valid
    expect(commerce::PackageProfile.new(name: "X", weight_oz: 0)).not_to be_valid
  end

  it "is used for the weight when pricing shipping" do
    box = commerce::PackageProfile.create!(name: "Box", weight_oz: 50)
    product = commerce::Product.create!(name: "Wig", base_price_cents: 10_000, package_profile: box)
    variant = commerce::Variant.create!(product: product, sku: "W1", stock_quantity: 1)
    cart = commerce::Cart.create!
    cart.cart_items.create!(variant: variant, quantity: 1)
    zone = commerce::ShippingZone.create!(name: "US", countries: ["US"])
    zone.rates.create!(name: "Light", amount_cents: 500, max_weight_oz: 40)
    zone.rates.create!(name: "Heavy", amount_cents: 1500, min_weight_oz: 40.01)
    result = commerce::Pricing.new(cart, country: "US").call
    expect(result.shipping_options.map(&:name)).to eq ["Heavy"]
  end
end

RSpec.describe "product types, tags and categories" do
  let(:commerce) { ParallexCms::Commerce }

  it "needs an address for a link-out product and refuses to put one in a cart" do
    bad = commerce::Product.new(name: "Book", base_price_cents: 100, product_type: "external", external_url: "javascript:alert(1)")
    expect(bad).not_to be_valid
    product = commerce::Product.create!(name: "Book", base_price_cents: 100, product_type: "external", external_url: "https://example.test/book")
    variant = commerce::Variant.create!(product: product, sku: "B", stock_quantity: 1)
    item = commerce::Cart.create!.cart_items.new(variant: variant, quantity: 1)
    expect(item).not_to be_valid
    expect(item.errors.full_messages.join).to match(/another website/)
  end

  it "won't sell a download that has no file" do
    product = commerce::Product.create!(name: "Pattern", base_price_cents: 500, product_type: "digital")
    product.update(active: true)
    expect(product.errors[:download]).to be_present
    expect(product.update(active: false)).to be true
  end

  it "keeps a group-in-a-group on the category text, and tags tidy" do
    product = commerce::Product.create!(name: "Bob", base_price_cents: 100, category_path: "Wigs > Short wigs", tags_text: "lace, Short ,lace,")
    expect(product.category).to eq "Wigs > Short wigs"
    expect(product.shop_category.path_name).to eq "Wigs > Short wigs"
    expect(product.tags).to eq %w[lace Short]
    product.update!(category_path: "")
    expect([product.category, product.category_id]).to eq [nil, nil]
  end

  it "needs only a name and country for a cart of downloads" do
    product = commerce::Product.create!(name: "Pattern", base_price_cents: 500, product_type: "digital")
    variant = commerce::Variant.create!(product: product, sku: "P", stock_quantity: 1)
    cart = commerce::Cart.create!(ship_name: "Pat", ship_country: "US")
    cart.cart_items.create!(variant: variant, quantity: 1)
    expect(cart.address?).to be true
    expect(commerce::Cart.create!(ship_name: "Pat", ship_country: "US").tap { |c| c.cart_items.create!(variant: commerce::Variant.create!(product: commerce::Product.create!(name: "Wig", base_price_cents: 1), sku: "Z", stock_quantity: 1), quantity: 1) }.address?).to be false
  end
end
