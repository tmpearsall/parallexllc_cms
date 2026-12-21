# frozen_string_literal: true

require "support/commerce_db"
require "ostruct"
require "erb"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/order_from_checkout_session", __dir__)
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/stripe_checkout_session", __dir__)

RSpec.describe "supplier ordering and holding a payment" do
  let(:commerce) { ParallexCms::Commerce }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }
  let(:stocked) { commerce::Product.create!(name: "Stock wig", price_dollars: "100") }
  let(:on_demand) { commerce::Product.create!(name: "Ordered wig", price_dollars: "200", made_to_order: true, supplier: "Acme Hair") }
  let(:printed) { commerce::Product.create!(name: "Printed", price_dollars: "10", made_to_order: true) }
  let(:stock_variant) { stocked.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
  let(:demand_variant) { on_demand.variants.create!(options: { "Color" => "Brown" }) }
  let(:cart) { commerce::Cart.create! }

  def stripe_session(id: "cs_1")
    OpenStruct.new(id: id, metadata: { "cart_id" => cart.id.to_s }, amount_total: cart.total_cents, payment_intent: "pi_1",
                   customer_details: OpenStruct.new(email: "buyer@example.test", name: "Pat"), customer_email: nil)
  end

  describe "which items are ordered from a supplier" do
    it "needs both made to order and a supplier" do
      expect(on_demand).to be_supplier_ordered
      expect(printed).not_to be_supplier_ordered
      expect(stocked).not_to be_supplier_ordered
    end

    it "holds the cart's payment only when it has such an item" do
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      expect(cart.needs_hold?).to be(false)
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      expect(cart.needs_hold?).to be(true)
    end
  end

  describe "asking Stripe" do
    before { allow(Stripe::Checkout::Session).to receive(:create) }

    def ask
      commerce::StripeCheckoutSession.new(cart, success_url: "https://x.test/ok", cancel_url: "https://x.test/no").create
    end

    it "only holds the card when something is ordered from a supplier" do
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      ask
      expect(Stripe::Checkout::Session).to have_received(:create).with(hash_including(payment_intent_data: { capture_method: "manual" }))
    end

    it "charges at once for stocked items" do
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      ask
      expect(Stripe::Checkout::Session).to have_received(:create).with(hash_not_including(:payment_intent_data))
    end
  end

  describe "the order that comes back" do
    it "is held, with its lines marked as needing ordering, when a supplier item is in it" do
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      commerce::OrderFromCheckoutSession.new(stripe_session).call
      order = commerce::Order.last
      expect(order).to be_held
      expect(order.stripe_payment_intent_id).to eq("pi_1")
      lines = order.order_items.index_by(&:product_name)
      expect(lines["Ordered wig"].supplier).to eq("Acme Hair")
      expect(lines["Ordered wig"].supplier_status).to eq("needs_ordering")
      expect(lines["Stock wig"].supplier_status).to be_nil
      expect(commerce::Order.needs_work).to include(order)
    end

    it "is paid at once when nothing is ordered from a supplier" do
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      commerce::OrderFromCheckoutSession.new(stripe_session).call
      expect(commerce::Order.last).to be_paid
    end
  end

  describe "charging or releasing the hold" do
    let(:order) do
      cart.cart_items.create!(variant: demand_variant, quantity: 1)
      cart.cart_items.create!(variant: stock_variant, quantity: 1)
      commerce::OrderFromCheckoutSession.new(stripe_session).call
      commerce::Order.last
    end

    it "charges the whole held amount and becomes a normal paid order" do
      allow(Stripe::PaymentIntent).to receive(:capture)
      expect(order.confirm_and_charge).to be_truthy
      expect(Stripe::PaymentIntent).to have_received(:capture).with("pi_1", { amount_to_capture: 30_000 })
      expect(order.reload).to be_paid
      expect(order.captured_cents).to eq(30_000)
    end

    it "leaves off a line the supplier cannot supply" do
      allow(Stripe::PaymentIntent).to receive(:capture)
      order.order_items.find_by(product_name: "Ordered wig").update!(supplier_status: "supplier_out")
      expect(order.amount_to_charge_cents).to eq(10_000)
      order.confirm_and_charge
      expect(Stripe::PaymentIntent).to have_received(:capture).with("pi_1", { amount_to_capture: 10_000 })
    end

    it "stays held and says why when Stripe refuses" do
      allow(Stripe::PaymentIntent).to receive(:capture).and_raise(Stripe::InvalidRequestError.new("expired", "pi_1"))
      expect(order.confirm_and_charge).to be(false)
      expect(order.errors.full_messages.join).to include("still on hold")
      expect(order.reload).to be_held
    end

    it "will not charge when every line is out" do
      order.order_items.update_all(supplier_status: "supplier_out", supplier: "Acme Hair")
      expect(order.confirm_and_charge).to be(false)
    end

    it "releases the hold when cancelled, charging nothing" do
      allow(Stripe::PaymentIntent).to receive(:cancel)
      expect(order.cancel).to be_truthy
      expect(Stripe::PaymentIntent).to have_received(:cancel).with("pi_1")
      expect(order.reload).to be_cancelled
    end

    it "cannot be shipped before it is charged" do
      expect(order.ship).to be(false)
      expect(order.errors.full_messages.join).to include("on hold")
    end

    it "cannot be charged twice" do
      allow(Stripe::PaymentIntent).to receive(:capture)
      order.confirm_and_charge
      expect(order.confirm_and_charge).to be(false)
    end

    it "warns near the end of the hold and cancels when Stripe lets it lapse" do
      expect(order.hold_ending_soon?).to be(false)
      order.update_column(:created_at, 6.days.ago)
      expect(order.hold_ending_soon?).to be(true)
      commerce::Order.hold_released_by_stripe("pi_1")
      expect(order.reload).to be_cancelled
    end
  end

  it "has an upgrade migration that adds the columns when missing and can run twice" do
    cols = { parallex_cms_commerce_products: [:supplier], parallex_cms_commerce_order_items: %i[supplier supplier_status],
             parallex_cms_commerce_orders: %i[stripe_payment_intent_id captured_cents] }
    cols.each { |table, names| names.each { |c| ActiveRecord::Base.connection.remove_column(table, c) } }
    [commerce::Product, commerce::OrderItem, commerce::Order].each(&:reset_column_information)
    source = ERB.new(File.read(File.join(templates, "add_supplier_ordering_and_payment_hold.rb.tt"))).result
    Object.class_eval(source) unless Object.const_defined?("AddSupplierOrderingAndPaymentHoldToParallexCmsCommerce")
    2.times { AddSupplierOrderingAndPaymentHoldToParallexCmsCommerce.new.up }
    [commerce::Product, commerce::OrderItem, commerce::Order].each(&:reset_column_information)
    expect(commerce::Product.column_names).to include("supplier")
    expect(commerce::OrderItem.column_names).to include("supplier", "supplier_status")
    expect(commerce::Order.column_names).to include("stripe_payment_intent_id", "captured_cents")
  ensure
    [commerce::Product, commerce::OrderItem, commerce::Order].each(&:reset_column_information)
  end
end
