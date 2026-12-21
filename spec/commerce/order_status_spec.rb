# frozen_string_literal: true

require "support/commerce_db"
require "securerandom"

RSpec.describe ParallexCms::Commerce::Order do
  let(:commerce) { ParallexCms::Commerce }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  def make_order(status: :paid, **extra)
    described_class.create!(
      { customer_email: "buyer@example.test", stripe_checkout_session_id: SecureRandom.hex(6),
        total_cents: 2_400, status: status }.merge(extra)
    )
  end

  # The in-memory tables are shared, so a spec that removes columns must put the cached column list back.
  def without_columns(*columns)
    columns.each { |column| ActiveRecord::Base.connection.remove_column(:parallex_cms_commerce_orders, column) }
    described_class.reset_column_information
    yield
  ensure
    described_class.reset_column_information
  end

  describe "#start_production" do
    it "moves a new order into production" do
      order = make_order(status: :paid)
      expect(order.start_production).to be(true)
      expect(order.reload).to be_in_production
    end

    %i[in_production fulfilled cancelled pending].each do |status|
      it "refuses an order that is #{status}" do
        order = make_order(status: status)
        expect(order.start_production).to be(false)
        expect(order.errors[:base]).to eq(["Only a new order can be put into production."])
        expect(order.reload.status).to eq(status.to_s)
      end
    end
  end

  describe "#ship" do
    it "marks a new order shipped and records the date and tracking" do
      order = make_order(status: :paid)
      expect(order.ship(tracking_number: " 9400 1118 ", tracking_carrier: "USPS")).to be(true)
      order.reload
      expect(order).to be_fulfilled
      expect(order.tracking_number).to eq("9400 1118")
      expect(order.tracking_carrier).to eq("USPS")
      expect(order.shipped_at).to be_within(5.seconds).of(Time.current)
    end

    it "ships an order that is in production" do
      order = make_order(status: :in_production)
      expect(order.ship).to be(true)
      expect(order.reload).to be_fulfilled
    end

    it "keeps tracking empty when none is given" do
      order = make_order
      order.ship(tracking_number: "  ", tracking_carrier: "")
      expect(order.reload.tracking_number).to be_nil
      expect(order.tracking_carrier).to be_nil
    end

    { fulfilled: "This order is already shipped.", cancelled: "A cancelled order cannot be shipped.",
      pending: "This order is not paid yet." }.each do |status, message|
      it "refuses an order that is #{status}" do
        order = make_order(status: status)
        expect(order.ship(tracking_number: "123")).to be(false)
        expect(order.errors[:base]).to eq([message])
        expect(order.reload.status).to eq(status.to_s)
        expect(order.tracking_number).to be_nil
      end
    end

    it "refuses tracking numbers that are far too long" do
      order = make_order
      expect(order.ship(tracking_number: "1" * 101)).to be(false)
      expect(order.errors[:tracking_number]).not_to be_empty
      expect(order.reload).to be_paid
    end
  end

  describe "#cancel" do
    %i[paid in_production].each do |status|
      it "cancels an order that is #{status}" do
        order = make_order(status: status)
        expect(order.cancel).to be(true)
        expect(order.reload).to be_cancelled
      end
    end

    it "refuses a shipped order and says to refund it in Stripe" do
      order = make_order(status: :fulfilled)
      expect(order.cancel).to be(false)
      expect(order.errors[:base].first).to include("Refund it in Stripe")
      expect(order.reload).to be_fulfilled
    end

    it "refuses an order that is already cancelled" do
      order = make_order(status: :cancelled)
      expect(order.cancel).to be(false)
      expect(order.errors[:base]).to eq(["This order is already cancelled."])
    end

    it "does not put stock back" do
      product = commerce::Product.create!(name: "Coaster", price_dollars: "5")
      variant = product.variants.create!(options: { "Color" => "Blue" }, stock_quantity: 3)
      order = make_order
      order.order_items.create!(product_name: "Coaster", variant_label: "Blue", quantity: 2, unit_price_cents: 500)
      order.cancel
      expect(variant.reload.stock_quantity).to eq(3)
    end
  end

  describe ".needs_work" do
    it "has new and in-production orders, and nothing else" do
      keep = [make_order(status: :paid), make_order(status: :in_production)]
      %i[pending fulfilled cancelled].each { |status| make_order(status: status) }
      expect(described_class.needs_work).to match_array(keep)
    end
  end

  describe "labels and summaries" do
    it "names each step in plain words" do
      expect(described_class.statuses.keys.map { |s| make_order(status: s).status_label })
        .to eq(["Waiting for payment", "New", "Shipped", "Cancelled", "In production", "Payment on hold", "Refunded"])
    end

    it "summarises where it ships as City, ST" do
      order = make_order(shipping_city: "Reston", shipping_state: "VA")
      expect(order.ship_to_summary).to eq("Reston, VA")
      expect(make_order.ship_to_summary).to eq("")
    end

    it "counts the units across its lines" do
      order = make_order
      order.order_items.create!(product_name: "A", quantity: 2, unit_price_cents: 100)
      order.order_items.create!(product_name: "B", quantity: 3, unit_price_cents: 100)
      expect(order.reload.units).to eq(5)
    end
  end

  describe "a shop that has not run the upgrade yet" do
    it "can still be moved through its steps, without tracking" do
      without_columns(:shipped_at, :tracking_carrier, :tracking_number) do
        order = make_order(status: :paid)
        expect(order.start_production).to be(true)
        expect(order.ship(tracking_number: "123", tracking_carrier: "UPS")).to be(true)
        expect(order.reload).to be_fulfilled
        expect(described_class.tracking_columns?).to be(false)
      end
    end
  end

  describe "the upgrade migration for shipping details" do
    it "adds the missing columns, and can run twice" do
      without_columns(:shipped_at, :tracking_carrier, :tracking_number) do
        source = ERB.new(File.read(File.join(templates, "add_fulfillment_to_orders.rb.tt"))).result
        Object.class_eval(source) unless Object.const_defined?(:AddFulfillmentToParallexCmsCommerceOrders)
        2.times { AddFulfillmentToParallexCmsCommerceOrders.new.up }
        described_class.reset_column_information
        expect(described_class.column_names).to include("shipped_at", "tracking_carrier", "tracking_number")
      end
    end
  end
end
