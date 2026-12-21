# frozen_string_literal: true

require "support/commerce_db"
require "erb"

RSpec.describe "commerce abandoned carts" do
  let(:commerce) { ParallexCms::Commerce }
  let(:product) { commerce::Product.create!(name: "Bob wig", price_dollars: "100") }
  let(:variant) { product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 5) }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  def cart_with_item(email: "pat@example.test", idle_for: 2.hours)
    cart = commerce::Cart.create!
    cart.cart_items.create!(variant: variant, quantity: 1)
    cart.update_columns(email: email, last_activity_at: idle_for.ago)
    cart
  end

  it "saves a good email and refuses a bad one" do
    cart = commerce::Cart.create!
    expect(cart.save_email("  pat@example.test ")).to be(true)
    expect(cart.reload.email).to eq("pat@example.test")
    expect(cart.save_email("not an email")).to be(false)
    expect(cart.reload.email).to eq("pat@example.test")
  end

  it "notes the time whenever the cart's items change" do
    cart = commerce::Cart.create!
    expect(cart.last_activity_at).to be_nil
    item = cart.cart_items.create!(variant: variant, quantity: 1)
    first = cart.reload.last_activity_at
    expect(first).to be_present
    cart.update_column(:last_activity_at, 3.hours.ago)
    item.destroy
    expect(cart.reload.last_activity_at).to be > 1.minute.ago
  end

  describe ".abandoned" do
    it "lists an idle open cart that has an email and items" do
      cart = cart_with_item
      expect(commerce::Cart.abandoned).to contain_exactly(cart)
    end

    it "leaves out a cart still being used" do
      cart_with_item(idle_for: 5.minutes)
      expect(commerce::Cart.abandoned).to be_empty
    end

    it "leaves out a cart with no email, no items, or already paid" do
      cart_with_item(email: nil)
      empty = commerce::Cart.create!
      empty.update_columns(email: "a@example.test", last_activity_at: 2.hours.ago)
      paid = cart_with_item
      paid.update!(status: :converted)
      expect(commerce::Cart.abandoned).to be_empty
    end
  end

  it "gives Stripe the shopper's email when the cart has one" do
    allow(Stripe::Checkout::Session).to receive(:create)
    cart = cart_with_item
    commerce::StripeCheckoutSession.new(cart, success_url: "https://x.test/ok", cancel_url: "https://x.test/no").create
    expect(Stripe::Checkout::Session).to have_received(:create).with(hash_including(customer_email: "pat@example.test"))
  end

  it "sends no email to Stripe when the cart has none" do
    allow(Stripe::Checkout::Session).to receive(:create)
    cart = commerce::Cart.create!
    cart.cart_items.create!(variant: variant, quantity: 1)
    commerce::StripeCheckoutSession.new(cart, success_url: "https://x.test/ok", cancel_url: "https://x.test/no").create
    expect(Stripe::Checkout::Session).to have_received(:create).with(hash_not_including(:customer_email))
  end

  it "has an upgrade migration that adds the columns when missing and can run twice" do
    columns = %i[email last_activity_at contacted_at]
    columns.each { |c| ActiveRecord::Base.connection.remove_column(:parallex_cms_commerce_carts, c) }
    commerce::Cart.reset_column_information
    expect(commerce::Cart.contact_columns?).to be(false)
    source = ERB.new(File.read(File.join(templates, "add_contact_to_carts.rb.tt"))).result
    Object.class_eval(source) unless Object.const_defined?("AddContactToParallexCmsCommerceCarts")
    2.times { AddContactToParallexCmsCommerceCarts.new.up }
    commerce::Cart.reset_column_information
    expect(commerce::Cart.column_names).to include(*columns.map(&:to_s))
  ensure
    commerce::Cart.reset_column_information
  end
end
