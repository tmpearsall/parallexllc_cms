# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe "what the shop owner can rename and switch" do
  let(:commerce) { ParallexCms::Commerce }

  def setting(**attrs)
    commerce::ShopSetting.create!(attrs)
  end

  def product(materials = "Gabor: Long wigs\nEnvy: Short wigs")
    commerce::Product.create!(name: "Tina", price_dollars: "120", materials_text: materials)
  end

  def line(product, picks)
    variant = product.variants.create!(stock_quantity: 5)
    commerce::Cart.create!.cart_items.build(variant: variant, quantity: 1, personalization_choices: picks)
  end

  def quote(**extra)
    commerce::QuoteRequest.new({ name: "Pat", email: "pat@example.test", item: "A wig" }.merge(extra))
  end

  describe "with nothing saved" do
    it "calls the first choice Material, asks for a phone number, and allows eight colors" do
      expect(commerce::ShopSetting.material_label).to eq("Material")
      expect(commerce::ShopSetting.quote_phone_required?).to be(true)
      expect(commerce::ShopSetting.quote_max_colors).to eq(8)
    end
  end

  describe "the first choice's name" do
    it "uses what the owner wrote, trimmed" do
      setting(material_label: "  Maker ")
      expect(commerce::ShopSetting.material_label).to eq("Maker")
    end

    it "goes back to Material when the owner blanks it" do
      setting(material_label: "")
      expect(commerce::ShopSetting.material_label).to eq("Material")
    end

    it "refuses a very long name" do
      expect(commerce::ShopSetting.new(material_label: "x" * 31)).not_to be_valid
    end

    it "is what the buyer's pick is saved and checked under" do
      setting(material_label: "Maker")
      item = line(product, { "Maker" => "gabor" })
      item.save!
      expect(item.reload.personalization_choices).to eq("Maker" => "Gabor")
      expect(item.material).to eq("Gabor")
      expect(item.personalization_summary).to include("Maker: Gabor")
    end

    it "asks for it by that name when it is missing" do
      setting(material_label: "Supplier")
      item = line(product, {})
      expect(item).not_to be_valid
      expect(item.errors.full_messages.join).to include("Choose Supplier")
    end
  end

  describe "the phone number on a quote" do
    it "is required by default" do
      expect(quote).not_to be_valid
      expect(quote(phone: "703-555-0142")).to be_valid
    end

    it "can be left out when the owner turns the rule off" do
      setting(quote_phone_required: false)
      expect(quote).to be_valid
    end

    it "is still checked when given, even when it is not required" do
      setting(quote_phone_required: false)
      expect(quote(phone: "call me")).not_to be_valid
    end
  end

  describe "how many colors a quote may ask for" do
    before { setting(quote_max_colors: 3) }

    it "follows the owner's number" do
      expect(commerce::QuoteRequest.max_colors).to eq(3)
      expect(quote(phone: "703-555-0142", color_count: 3)).to be_valid
      expect(quote(phone: "703-555-0142", color_count: 4)).not_to be_valid
    end

    it "must be a sensible number" do
      expect(commerce::ShopSetting.new(quote_max_colors: 0)).not_to be_valid
      expect(commerce::ShopSetting.new(quote_max_colors: 51)).not_to be_valid
      expect(commerce::ShopSetting.new(quote_max_colors: 50)).to be_valid
    end
  end

  describe "the upgrade" do
    it "is safe to run on a shop that already has the columns" do
      expect { 2.times { AddChoiceAndQuoteSettingsToParallexCmsCommerce.new.up } }.not_to raise_error
      expect(commerce::ShopSetting.column_names).to include("material_label", "quote_phone_required", "quote_max_colors")
    end
  end
end
