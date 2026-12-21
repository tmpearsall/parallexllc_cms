# frozen_string_literal: true

require "support/commerce_db"
require "ostruct"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/order_from_checkout_session", __dir__)

RSpec.describe ParallexCms::Commerce::OrderFromCheckoutSession do
  let(:product) { ParallexCms::Commerce::Product.create!(name: "Bob wig", price_dollars: "100") }
  let(:variant) { product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
  let(:cart) { ParallexCms::Commerce::Cart.create! }

  def stripe_session(id: "cs_1", cart_id: cart.id, total: 20_000)
    OpenStruct.new(
      id: id, metadata: { "cart_id" => cart_id.to_s }, amount_total: total,
      customer_details: OpenStruct.new(email: "buyer@example.test"), customer_email: nil
    )
  end

  before { cart.cart_items.create!(variant: variant, quantity: 2, personalization_text: nil) }

  it "turns a paid session into an order with its lines" do
    described_class.new(stripe_session).call
    order = ParallexCms::Commerce::Order.last
    expect(order.customer_email).to eq("buyer@example.test")
    expect(order.total_cents).to eq(20_000)
    expect(order.order_items.map { |i| [i.product_name, i.variant_label, i.quantity, i.unit_price_cents] })
      .to eq([["Bob wig", "Black", 2, 10_000]])
  end

  it "takes the sold quantity off the stock" do
    described_class.new(stripe_session).call
    expect(variant.reload.stock_quantity).to eq(3)
  end

  it "marks the cart as converted" do
    described_class.new(stripe_session).call
    expect(cart.reload).to be_converted
  end

  it "makes one order when Stripe delivers the same event twice" do
    2.times { described_class.new(stripe_session).call }
    expect(ParallexCms::Commerce::Order.count).to eq(1)
    expect(variant.reload.stock_quantity).to eq(3)
  end

  it "ignores a session whose cart is unknown" do
    described_class.new(stripe_session(cart_id: 0)).call
    expect(ParallexCms::Commerce::Order.count).to eq(0)
  end

  it "leaves stock alone for a made-to-order product" do
    product.update!(made_to_order: true)
    described_class.new(stripe_session).call
    expect(ParallexCms::Commerce::Order.count).to eq(1)
    expect(variant.reload.stock_quantity).to eq(5)
  end
end
