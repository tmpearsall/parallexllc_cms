# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe "commerce cart" do
  let(:product) { ParallexCms::Commerce::Product.create!(name: "Bob wig", price_dollars: "100") }
  let(:variant) { product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 3) }
  let(:cart) { ParallexCms::Commerce::Cart.create! }

  it "starts open" do
    expect(cart).to be_open
  end

  it "adds up the price each line was added at, times its quantity" do
    cart.cart_items.create!(variant: variant, quantity: 2)
    other = product.variants.create!(options: { "Color" => "Brown" }, price_dollars: "50", stock_quantity: 5)
    cart.cart_items.create!(variant: other, quantity: 1)
    expect(cart.total_cents).to eq(25_000)
  end

  it "keeps the price a customer was shown, even if the product price changes later" do
    item = cart.cart_items.create!(variant: variant, quantity: 1)
    product.update!(price_dollars: "999")
    expect(item.reload.unit_price_cents).to eq(10_000)
    expect(cart.total_cents).to eq(10_000)
  end

  it "refuses more than is in stock" do
    item = cart.cart_items.build(variant: variant, quantity: 4)
    expect(item).not_to be_valid
    expect(item.errors[:quantity]).to include("exceeds available stock")
  end

  it "refuses a quantity of zero or less" do
    expect(cart.cart_items.build(variant: variant, quantity: 0)).not_to be_valid
  end

  context "when the product takes personalization" do
    before { product.update!(personalization_enabled: true) }

    it "requires the text" do
      item = cart.cart_items.build(variant: variant, quantity: 1)
      expect(item).not_to be_valid
      expect(item.errors[:personalization_text]).not_to be_empty
    end

    it "accepts it when given" do
      item = cart.cart_items.build(variant: variant, quantity: 1, personalization_text: "T.P.")
      expect(item).to be_valid
    end
  end
end

RSpec.describe "commerce made-to-order products" do
  let(:product) { ParallexCms::Commerce::Product.create!(name: "Gingerbread man", price_dollars: "12", made_to_order: true) }
  let(:variant) { product.variants.create!(stock_quantity: 0) }
  let(:cart) { ParallexCms::Commerce::Cart.create! }

  it "can be bought with no stock on hand" do
    item = cart.cart_items.build(variant: variant, quantity: 25)
    expect(item).to be_valid
  end

  it "still has a real stock limit when the product is not made to order" do
    product.update!(made_to_order: false)
    expect(cart.cart_items.build(variant: variant, quantity: 1)).not_to be_valid
  end
end
