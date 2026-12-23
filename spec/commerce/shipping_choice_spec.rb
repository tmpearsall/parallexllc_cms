# frozen_string_literal: true

require "support/commerce_db"
require "erb"

RSpec.describe "Shipping choice" do
  let(:commerce) { ParallexCms::Commerce }
  let(:settings) { commerce::ShopSetting }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  def physical(name = "Coaster")
    commerce::Product.create!(name: name, price_dollars: "10")
  end

  before do
    settings.delete_all
    commerce::ShippingZone.delete_all
    commerce::Product.delete_all
  end

  after { settings.reset_column_information }

  it "starts undecided, so a shop with nothing set up is not silently free" do
    expect(settings.shipping_decided?).to be(false)
    expect(settings.new.free_shipping_ok).to be(false)
  end

  it "asks for setup only when something ships" do
    expect(settings.shipping_unset?).to be(false)
    physical
    expect(settings.shipping_unset?).to be(true)
  end

  it "does not ask for setup for downloads or items sold elsewhere" do
    commerce::Product.create!(name: "Pattern", price_dollars: "5", product_type: "digital")
    expect(settings.shipping_unset?).to be(false)
  end

  it "is decided once there is a shipping zone" do
    physical
    commerce::ShippingZone.create!(name: "US", countries: ["US"])
    expect(settings.shipping_decided?).to be(true)
    expect(settings.shipping_unset?).to be(false)
  end

  it "is decided once the owner says they ship free" do
    physical
    settings.current.update!(free_shipping_ok: true)
    expect(settings.shipping_decided?).to be(true)
    expect(settings.shipping_unset?).to be(false)
  end

  it "lets the owner take it back" do
    settings.current.update!(free_shipping_ok: true)
    settings.current.update!(free_shipping_ok: false)
    expect(settings.shipping_decided?).to be(false)
  end

  describe "a cart" do
    let(:product) { physical }
    let(:variant) { product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 3) }
    let(:cart) { commerce::Cart.create! }

    it "has things to ship, which is what holds checkout until shipping is set up" do
      cart.cart_items.create!(variant: variant, quantity: 1)
      expect(cart.physical_items?).to be(true)
      expect(settings.shipping_decided?).to be(false)
    end
  end

  describe "the upgrade" do
    def old_schema
      ActiveRecord::Base.connection.remove_column(:parallex_cms_commerce_shop_settings, :free_shipping_ok)
      settings.reset_column_information
    end

    def upgrade
      Object.class_eval(ERB.new(File.read(File.join(templates, "add_shipping_choice.rb.tt"))).result) unless Object.const_defined?(:AddShippingChoiceToParallexCmsCommerce)
      2.times { AddShippingChoiceToParallexCmsCommerce.new.up }
      settings.reset_column_information
    end

    it "keeps a shop that already has products working as it did" do
      physical
      old_schema
      expect(settings.shipping_decided?).to be(true) # no column yet: the old behaviour
      upgrade
      expect(settings.order(:id).first.free_shipping_ok).to be(true)
      expect(settings.shipping_decided?).to be(true)
    end

    it "leaves a new shop undecided" do
      old_schema
      upgrade
      expect(settings.count).to eq(0)
      expect(settings.new.free_shipping_ok).to be(false)
    end

    it "is registered with the install and the upgrade" do
      root = File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce", __dir__)
      expect(File.read(File.join(root, "install_generator.rb"))).to include("add_shipping_choice.rb.tt")
      expect(File.read(File.join(root, "upgrade_generator.rb"))).to include('"add_shipping_choice"')
    end
  end
end
