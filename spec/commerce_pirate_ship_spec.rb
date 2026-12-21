# frozen_string_literal: true

require "spec_helper"
require "csv"
require_relative "support/commerce_db"

RSpec.describe "Pirate Ship export and tracking import" do
  let(:commerce) { ParallexCms::Commerce }

  def make_order(id_suffix, status: :paid, items: [{ name: "Coaster", weight: 4.5, dims: [6, 6, 2.5], qty: 1 }], name: "Pat Lee")
    order = commerce::Order.create!(customer_email: "pat#{id_suffix}@example.test", customer_name: name, status: status,
                                    stripe_checkout_session_id: "cs_#{id_suffix}", total_cents: 1500,
                                    shipping_name: name, shipping_line1: "1 Main St", shipping_city: "Reston",
                                    shipping_state: "VA", shipping_postal_code: "20190", shipping_country: "US")
    items.each do |item|
      length, width, height = item[:dims] || [nil, nil, nil]
      order.order_items.create!(product_name: item[:name], variant_label: "", quantity: item[:qty], unit_price_cents: 1500,
                                weight_oz: item[:weight], length_in: length, width_in: width, height_in: height)
    end
    order
  end

  describe ParallexCms::Commerce::PirateShipExport do
    it "lists paid orders with address, weight and box size, and leaves out shipped ones" do
      ready = make_order(1, items: [{ name: "Coaster", weight: 4.5, dims: [6, 6, 2.5], qty: 2 }])
      make_order(2, status: :fulfilled)
      rows = CSV.parse(described_class.new.csv, headers: true)
      expect(rows.size).to eq 1
      row = rows.first
      expect(row["Order ID"]).to eq ready.id.to_s
      expect([row["Weight (oz)"], row["Length (in)"], row["Width (in)"], row["Height (in)"]]).to eq %w[9 6 6 2.5]
      expect([row["Address Line 1"], row["City"], row["State"], row["ZIP"], row["Country"]]).to eq ["1 Main St", "Reston", "VA", "20190", "US"]
      expect(row["Contents"]).to eq "2 x Coaster"
    end

    it "leaves weight and size blank when the items disagree or have none" do
      make_order(3, items: [{ name: "A", weight: 4, dims: [6, 6, 2], qty: 1 }, { name: "B", weight: 8, dims: [10, 8, 4], qty: 1 }])
      make_order(4, items: [{ name: "C", weight: nil, qty: 1 }])
      rows = CSV.parse(described_class.new.csv, headers: true)
      expect(rows[0]["Weight (oz)"]).to eq "12"
      expect(rows[0]["Length (in)"]).to be_nil
      expect(rows[1]["Weight (oz)"]).to be_nil
    end

    it "defuses spreadsheet formulas in names" do
      make_order(5, name: "=HYPERLINK(\"x\")")
      expect(CSV.parse(described_class.new.csv, headers: true).first["Name"]).to start_with("'=")
    end
  end

  describe ParallexCms::Commerce::TrackingImport do
    it "reads headings in any order, works out the carrier and finds what can be shipped" do
      a = make_order(10)
      shipped = make_order(11, status: :fulfilled)
      text = "Tracking Number,Order ID,Carrier\n9400111899223456789012,#{a.id},\n1Z999AA10123456784,#{shipped.id},UPS\nABC,9999,\n"
      import = described_class.new(text)
      expect(import.fatal).to be_nil
      expect(import.rows.map(&:state)).to eq %i[ready already missing]
      expect(import.rows.first.carrier).to eq "USPS"
      expect(import.apply!).to eq [a]
      expect([a.reload.status, a.tracking_number, a.tracking_carrier]).to eq ["fulfilled", "9400111899223456789012", "USPS"]
    end

    it "reads pasted lines with no heading" do
      a = make_order(12)
      import = described_class.new("##{a.id}, 1Z999AA10123456784\n")
      expect(import.ready_rows.map(&:order)).to eq [a]
      expect(import.ready_rows.first.carrier).to eq "UPS"
    end

    it "says plainly when it cannot find the columns, and ignores unpaid orders" do
      expect(described_class.new("foo,bar\n1,2\n").rows.first.state).to eq :bad
      pending_order = make_order(13, status: :pending)
      expect(described_class.new("#{pending_order.id},TRACK1").rows.first.state).to eq :not_ready
      expect(described_class.new("  ").fatal).to match(/nothing to read/i)
    end
  end

  it "builds a tracking link for known carriers" do
    order = make_order(20)
    order.update!(tracking_number: "1Z 999", tracking_carrier: "UPS")
    expect(order.tracking_url).to eq "https://www.ups.com/track?tracknum=1Z999"
    order.update!(tracking_carrier: "Other")
    expect(order.tracking_url).to be_nil
  end
end

RSpec.describe ParallexCms::Commerce::Refunder do
  let(:commerce) { ParallexCms::Commerce }
  let(:product) { commerce::Product.create!(name: "Coaster", base_price_cents: 1500) }
  let!(:variant) { commerce::Variant.create!(product: product, sku: "C", stock_quantity: 3) }
  let(:order) do
    o = commerce::Order.create!(customer_email: "a@example.test", status: :paid, stripe_checkout_session_id: "cs_r",
                                total_cents: 3000, stripe_payment_intent_id: "pi_r")
    o.order_items.create!(product_id: product.id, product_name: "Coaster", variant_label: "", quantity: 2, unit_price_cents: 1500)
    o
  end

  def stripe_returns(id = "re_1")
    allow(Stripe::Refund).to receive(:create).and_return(double(id: id))
  end

  it "refunds part, then the rest, and marks the order refunded" do
    stripe_returns
    first = described_class.new(order, amount_cents: 1000, reason: "damaged").call
    expect(first.amount_cents).to eq 1000
    expect([order.reload.status, order.refunded_cents, order.refundable_cents]).to eq ["paid", 1000, 2000]
    described_class.new(order, amount_cents: 2000).call
    expect(order.reload.status).to eq "refunded"
    expect(order.refundable?).to be false
  end

  it "refuses more than is left, and nothing is recorded when Stripe fails" do
    refunder = described_class.new(order, amount_cents: 99_999)
    expect(refunder.call).to be_nil
    expect(refunder.error).to match(/at most \$30.00/)
    allow(Stripe::Refund).to receive(:create).and_raise(Stripe::APIError.new("down"))
    failing = described_class.new(order, amount_cents: 500)
    expect(failing.call).to be_nil
    expect(failing.error).to match(/Nothing was changed/)
    expect([order.reload.refunded_cents, order.refunds.count]).to eq [0, 0]
  end

  it "puts items back in stock only for a full refund when asked" do
    stripe_returns
    described_class.new(order, amount_cents: 3000, restock: true).call
    expect(variant.reload.stock_quantity).to eq 5
  end
end
