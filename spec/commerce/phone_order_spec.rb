# frozen_string_literal: true

require "support/commerce_db"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/manual_order", __dir__)

RSpec.describe "phone orders and receipts" do
  let(:commerce) { ParallexCms::Commerce }
  let(:product) { commerce::Product.create!(name: "Bob wig", price_dollars: "100") }
  let(:variant) { product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
  let(:details) { { customer_name: "Pat Buyer", customer_phone: "555-0100", shipping_line1: "1 Main", shipping_city: "Reston", shipping_state: "VA" } }

  def cart_for(variant, quantity = 2)
    cart = commerce::Cart.create!(source: "phone")
    cart.cart_items.create!(variant: variant, quantity: quantity)
    cart
  end

  it "records a paid phone order with no email, takes stock, and closes the cart" do
    cart = cart_for(variant)
    order = commerce::ManualOrder.new(cart, details, "Cash").call
    expect(order).to be_paid
    expect(order).to be_phone_order
    expect(order.payment_label).to eq("Cash")
    expect(order.total_cents).to eq(20_000)
    expect(order.customer_phone).to eq("555-0100")
    expect(order.ship_to_lines).to include("1 Main", "Reston, VA")
    expect(order.order_items.first.quantity).to eq(2)
    expect(variant.reload.stock_quantity).to eq(3)
    expect(cart.reload).to be_converted
    expect(order.receipt_available?).to be(true)
  end

  it "does not let an unknown payment method through" do
    expect(commerce::ManualOrder.new(cart_for(variant), details, "Bitcoin").call.payment_label).to eq("Other")
  end

  it "still requires an email on web orders" do
    order = commerce::Order.new(customer_email: "", stripe_checkout_session_id: "cs_x", total_cents: 1, status: :paid)
    expect(order).not_to be_valid
  end

  it "marks supplier lines on a phone order as needing ordering" do
    ordered = commerce::Product.create!(name: "Ordered", price_dollars: "50", made_to_order: true, supplier: "Acme")
    order = commerce::ManualOrder.new(cart_for(ordered.variants.create!(options: { "Color" => "Red" })), details, "Check").call
    expect(order.order_items.first.supplier_status).to eq("needs_ordering")
  end

  describe "the receipt" do
    it "uses the date and amount actually paid, and how it was paid" do
      order = commerce::ManualOrder.new(cart_for(variant), details, "Check").call
      expect(order.paid_on).to eq(order.paid_at)
      expect(order.amount_paid_cents).to eq(20_000)
      expect(order.payment_label).to eq("Check")
    end

    it "is not available while the card is only held" do
      order = commerce::Order.create!(customer_email: "a@b.test", stripe_checkout_session_id: "cs_h", total_cents: 100, status: :held)
      expect(order.receipt_available?).to be(false)
    end

    it "leaves off a line the supplier could not supply, and shows the amount really charged" do
      order = commerce::Order.create!(customer_email: "a@b.test", stripe_checkout_session_id: "cs_p", total_cents: 30_000,
                                      status: :paid, captured_cents: 10_000)
      order.order_items.create!(product_name: "Kept", quantity: 1, unit_price_cents: 10_000)
      order.order_items.create!(product_name: "Out", quantity: 1, unit_price_cents: 20_000, supplier: "Acme", supplier_status: "supplier_out")
      expect(order.receipt_items.map(&:product_name)).to eq(["Kept"])
      expect(order.amount_paid_cents).to eq(10_000)
    end

    it "builds the header from the shop's settings" do
      commerce::ShopSetting.create!(shop_name: "Sample Shop", shop_address: "1 Main St\nReston, VA", shop_phone: "555-0100", receipt_note: "Thank you")
      expect(commerce::ShopSetting.receipt_header).to eq(["Sample Shop", "1 Main St", "Reston, VA", "555-0100"])
      expect(commerce::ShopSetting.receipt_note).to eq("Thank you")
    end
  end

  it "shows only a shop's categories that have active products" do
    commerce::Product.create!(name: "A", price_dollars: "1", category: "  Lace  front ")
    commerce::Product.create!(name: "B", price_dollars: "1", category: "Toppers", active: false)
    expect(commerce::Product.categories).to eq(["Lace front"])
  end

  it "has an upgrade migration for phone orders, receipts and category that can run twice" do
    templates = File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__)
    conn = ActiveRecord::Base.connection
    drop = { parallex_cms_commerce_carts: %i[source customer_phone], parallex_cms_commerce_orders: %i[source customer_phone payment_method paid_at],
             parallex_cms_commerce_shop_settings: %i[shop_address shop_phone receipt_note], parallex_cms_commerce_products: %i[category] }
    drop.each { |t, cols| cols.each { |c| conn.remove_column(t, c) } }
    [commerce::Cart, commerce::Order, commerce::ShopSetting, commerce::Product].each(&:reset_column_information)
    { "add_phone_orders_and_receipts.rb.tt" => "AddPhoneOrdersAndReceiptsToParallexCmsCommerce",
      "add_category_to_products.rb.tt" => "AddCategoryToParallexCmsCommerceProducts" }.each do |file, klass|
      Object.class_eval(ERB.new(File.read(File.join(templates, file))).result) unless Object.const_defined?(klass)
      2.times { Object.const_get(klass).new.up }
    end
    [commerce::Cart, commerce::Order, commerce::ShopSetting, commerce::Product].each(&:reset_column_information)
    drop.each { |t, cols| cols.each { |c| expect(conn.column_exists?(t, c)).to be(true) } }
  ensure
    [commerce::Cart, commerce::Order, commerce::ShopSetting, commerce::Product].each(&:reset_column_information)
  end
end
