# frozen_string_literal: true

require "support/commerce_db"
require "ostruct"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/order_from_checkout_session", __dir__)
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/stripe_checkout_session", __dir__)

RSpec.describe "Shipping address on orders" do
  let(:commerce) { ParallexCms::Commerce }
  let(:product) { commerce::Product.create!(name: "Bob wig", price_dollars: "100") }
  let(:variant) { product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
  let(:cart) { commerce::Cart.create! }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  let(:address) do
    OpenStruct.new(line1: "12 Main St", line2: "Apt 4", city: "Reston", state: "VA", postal_code: "20190", country: "US")
  end
  let(:shipping_details) { OpenStruct.new(name: "Pat Buyer", address: address) }

  before { cart.cart_items.create!(variant: variant, quantity: 1) }

  def stripe_session(**extra)
    OpenStruct.new(
      id: "cs_1", metadata: { "cart_id" => cart.id.to_s }, amount_total: 10_000,
      customer_details: OpenStruct.new(email: "buyer@example.test", name: "Card Holder"), customer_email: nil, **extra
    )
  end

  def run_migration(file, class_name)
    source = ERB.new(File.read(File.join(templates, file))).result
    Object.class_eval(source) unless Object.const_defined?(class_name)
    Object.const_get(class_name).new.up
  end

  # The in-memory tables are shared, so a spec that removes columns must put the cached column list back.
  def without_columns(table, *columns)
    columns.each { |column| ActiveRecord::Base.connection.remove_column(table, column) }
    commerce::Order.reset_column_information
    yield
  ensure
    commerce::Order.reset_column_information
  end

  describe "saving the address from Stripe" do
    it "stores the address Stripe collected (older API: shipping_details on the session)" do
      commerce::OrderFromCheckoutSession.new(stripe_session(shipping_details: shipping_details)).call
      order = commerce::Order.last
      expect(order.ship_to_lines).to eq(["Pat Buyer", "12 Main St", "Apt 4", "Reston, VA 20190", "US"])
    end

    it "stores the address when Stripe sends it under collected_information (newer API)" do
      session = stripe_session(collected_information: OpenStruct.new(shipping_details: shipping_details))
      commerce::OrderFromCheckoutSession.new(session).call
      expect(commerce::Order.last.shipping_postal_code).to eq("20190")
    end

    it "names the customer from the shipping name" do
      commerce::OrderFromCheckoutSession.new(stripe_session(shipping_details: shipping_details)).call
      expect(commerce::Order.last.customer_name).to eq("Pat Buyer")
    end

    it "names the customer from the card when there is no shipping name" do
      commerce::OrderFromCheckoutSession.new(stripe_session).call
      expect(commerce::Order.last.customer_name).to eq("Card Holder")
    end

    it "still makes the order when Stripe sent no address" do
      commerce::OrderFromCheckoutSession.new(stripe_session).call
      order = commerce::Order.last
      expect(order).to be_paid
      expect(order.shipping_address?).to be(false)
      expect(order.ship_to_lines).to eq([])
    end
  end

  describe "a shop that has not run the upgrade yet" do
    it "still saves a paid order, without the address" do
      without_columns(:parallex_cms_commerce_orders, :shipping_name, :shipping_line1, :shipping_line2,
                      :shipping_city, :shipping_state, :shipping_postal_code, :shipping_country) do
        commerce::OrderFromCheckoutSession.new(stripe_session(shipping_details: shipping_details)).call
        order = commerce::Order.last
        expect(order.customer_email).to eq("buyer@example.test")
        expect(order.shipping_address?).to be(false)
      end
    end
  end

  describe "the upgrade migrations" do
    it "add the missing address columns, and can run twice" do
      columns = %i[shipping_name shipping_line1 shipping_line2 shipping_city shipping_state shipping_postal_code shipping_country]
      without_columns(:parallex_cms_commerce_orders, *columns) do
        2.times { run_migration("add_shipping_address_to_orders.rb.tt", "AddShippingAddressToParallexCmsCommerceOrders") }
        commerce::Order.reset_column_information
        expect(commerce::Order.column_names).to include(*columns.map(&:to_s))
      end
    end

    it "add the product columns when missing, and can run twice" do
      without_columns(:parallex_cms_commerce_products, :made_to_order, :try_on_enabled) do
        2.times do
          run_migration("add_made_to_order_and_try_on_to_products.rb.tt", "AddMadeToOrderAndTryOnToParallexCmsCommerceProducts")
        end
        commerce::Product.reset_column_information
        expect(commerce::Product.column_names).to include("made_to_order", "try_on_enabled")
      end
    ensure
      commerce::Product.reset_column_information
    end
  end

  describe "asking Stripe for the address" do
    before { allow(Stripe::Checkout::Session).to receive(:create) }

    def requested_countries
      commerce::StripeCheckoutSession.new(cart, success_url: "https://x.test/ok", cancel_url: "https://x.test/no").create
      expect(Stripe::Checkout::Session).to have_received(:create) do |args|
        return args.dig(:shipping_address_collection, :allowed_countries)
      end
    end

    it "asks for a United States address by default" do
      expect(requested_countries).to eq(["US"])
    end

    it "uses the countries a shop sets" do
      commerce.shipping_countries = %w[US CA]
      expect(requested_countries).to eq(%w[US CA])
    ensure
      commerce.shipping_countries = nil
    end
  end
end
