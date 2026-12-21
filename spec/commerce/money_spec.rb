# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe "commerce prices" do
  describe ParallexCms::Commerce, ".dollars_to_cents" do
    {
      "49.99" => 4999,
      "12" => 1200,
      "$1,250" => 125_000,
      " 5.5 " => 550,
      "0" => 0,
      "0.01" => 1,
      "19.90" => 1990
    }.each do |input, cents|
      it "turns #{input.inspect} into #{cents} cents" do
        expect(described_class.dollars_to_cents(input)).to eq(cents)
      end
    end

    it "is exact where floating point is not (19.99 * 100 is 1998.9999... as a float)" do
      expect(described_class.dollars_to_cents("19.99")).to eq(1999)
    end

    ["abc", "", "-5", "1.234", "1..2", "12.", ".5", "1e3", "5 dollars"].each do |input|
      it "rejects #{input.inspect}" do
        expect(described_class.dollars_to_cents(input)).to be_nil
      end
    end

    it "rejects nil" do
      expect(described_class.dollars_to_cents(nil)).to be_nil
    end
  end

  describe ParallexCms::Commerce::Product do
    it "stores the dollar amount it is given as cents and shows it back with two places" do
      product = described_class.new(name: "Bob wig", price_dollars: "149.5")
      expect(product.base_price_cents).to eq(14_950)
      expect(product.price_dollars).to eq("149.50")
    end

    it "is invalid when the price is not a real amount" do
      product = described_class.new(name: "Bob wig", price_dollars: "abc")
      expect(product).not_to be_valid
      expect(product.errors[:base_price_cents]).not_to be_empty
    end

    it "needs a name" do
      expect(described_class.new(price_dollars: "10")).not_to be_valid
    end

    it "lists only active products in the shop" do
      shown = described_class.create!(name: "Shown", price_dollars: "10")
      described_class.create!(name: "Hidden", price_dollars: "10", active: false)
      expect(described_class.active).to contain_exactly(shown)
    end
  end

  describe ParallexCms::Commerce::Variant do
    let(:product) { ParallexCms::Commerce::Product.create!(name: "Bob wig", price_dollars: "100") }

    it "uses the product's price when it has none of its own" do
      variant = product.variants.create!(options: { "Color" => "Black" }, stock_quantity: 1)
      expect(variant.effective_price_cents).to eq(10_000)
    end

    it "uses its own price when it has one" do
      variant = product.variants.create!(options: { "Color" => "Black" }, price_dollars: "179", stock_quantity: 1)
      expect(variant.effective_price_cents).to eq(17_900)
    end

    it "treats a blank price as 'use the product's price'" do
      variant = product.variants.build(price_dollars: "  ")
      expect(variant.price_cents).to be_nil
    end

    it "labels itself from the options it has" do
      expect(described_class.new(options: { "Color" => "Black", "Length" => "14 in" }).label).to eq("Black / 14 in")
      expect(described_class.new(options: { "Color" => "Black" }).label).to eq("Black")
      expect(described_class.new.label).to be_nil
    end

    it "reports stock against a quantity" do
      variant = described_class.new(stock_quantity: 2)
      expect(variant.in_stock?(2)).to be(true)
      expect(variant.in_stock?(3)).to be(false)
    end

    it "does not allow negative stock" do
      expect(product.variants.build(stock_quantity: -1)).not_to be_valid
    end
  end
end
