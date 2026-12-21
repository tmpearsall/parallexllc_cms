# frozen_string_literal: true

require "support/commerce_db"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/catalog_import", __dir__)

RSpec.describe "how a product is supplied, and its lead time" do
  let(:commerce) { ParallexCms::Commerce }

  def make(**attrs)
    commerce::Product.create!({ name: "Thing", price_dollars: "10" }.merge(attrs))
  end

  describe "supply" do
    it "is stocked unless said otherwise" do
      expect(make.supply).to eq("stocked")
    end

    it "made to order has no stock limit and no supplier" do
      product = make(supply: "made_to_order", supplier: "Ignored Co")
      expect(product.made_to_order).to be(true)
      expect(product.supplier).to be_nil
      expect(product.supply).to eq("made_to_order")
      expect(product).not_to be_supplier_ordered
    end

    it "from a supplier needs the supplier named" do
      product = make(supply: "supplier", supplier: "Acme Hair")
      expect(product.supply).to eq("supplier")
      expect(product).to be_supplier_ordered
    end

    it "is refused when it is from a supplier and none is named" do
      product = commerce::Product.new(name: "Wig", price_dollars: "50", supply: "supplier")
      expect(product).not_to be_valid
      expect(product.errors[:supplier]).not_to be_empty
    end

    it "is refused when the word is not one of the three" do
      product = commerce::Product.new(name: "Wig", price_dollars: "50", supply: "magic")
      expect(product).not_to be_valid
      expect(product.errors[:supply]).not_to be_empty
    end

    it "going back to stocked clears the supplier and the made-to-order flag" do
      product = make(supply: "supplier", supplier: "Acme Hair")
      product.update!(supply: "stocked", supplier: "Acme Hair")
      expect(product.reload.supply).to eq("stocked")
      expect(product.made_to_order).to be(false)
      expect(product.supplier).to be_nil
    end

    it "reads a product saved the old way (flag plus supplier) as from a supplier" do
      product = make(made_to_order: true, supplier: "Acme Hair")
      expect(commerce::Product.find(product.id).supply).to eq("supplier")
      expect(commerce::Product.find(make(name: "Printed", made_to_order: true).id).supply).to eq("made_to_order")
    end
  end

  describe "lead time" do
    it "says nothing when none is given" do
      expect(make.lead_time_text).to be_nil
    end

    it "gives a range for something kept in stock" do
      expect(make(lead_days_min: 3, lead_days_max: 5).lead_time_text).to eq("Ships in 3 to 5 days")
    end

    it "says ready, not ships, for something made or ordered" do
      expect(make(supply: "made_to_order", lead_days_min: 3, lead_days_max: 5).lead_time_text).to eq("Ready in 3 to 5 days")
    end

    it "reads one day, one number and same day naturally" do
      expect(make(lead_days_min: 1, lead_days_max: 1).lead_time_text).to eq("Ships in 1 day")
      expect(make(lead_days_max: 7).lead_time_text).to eq("Ships in 7 days")
      expect(make(lead_days_min: 0, lead_days_max: 0).lead_time_text).to eq("Ships the same day")
    end

    it "refuses a longest time shorter than the shortest, and negatives" do
      expect(commerce::Product.new(name: "A", price_dollars: "1", lead_days_min: 5, lead_days_max: 3)).not_to be_valid
      expect(commerce::Product.new(name: "A", price_dollars: "1", lead_days_min: -1)).not_to be_valid
    end
  end

  describe "the spreadsheet import" do
    let(:header) { "sku,product_name,price,stock,supply,supplier,lead_days_min,lead_days_max\n" }

    def import(rows)
      ParallexCms::Commerce::CatalogImport.new(header + rows)
    end

    it "sets supply and lead time on the new product" do
      import("D1,Duck coaster,12.00,,made_to_order,,3,5\nW1,Long wave,249,,supplier,Acme Hair,5,10\nS1,Shelf item,5,4,stocked,,,\n").apply!
      duck = commerce::Product.find_by!(name: "Duck coaster")
      expect([duck.supply, duck.lead_time_text]).to eq(["made_to_order", "Ready in 3 to 5 days"])
      wave = commerce::Product.find_by!(name: "Long wave")
      expect([wave.supply, wave.supplier]).to eq(["supplier", "Acme Hair"])
      expect(commerce::Product.find_by!(name: "Shelf item").lead_time_text).to be_nil
    end

    it "still reads an older sheet that says order_type and made_here" do
      text = "sku,product_name,price,order_type\nD1,Duck coaster,12.00,made_here\n"
      expect(ParallexCms::Commerce::CatalogImport.new(text).apply![:create]).to eq(1)
      expect(commerce::Product.find_by!(name: "Duck coaster").supply).to eq("made_to_order")
    end

    it "marks a bad supply word or bad days as an error and saves nothing" do
      result = import("A1,A,5,,magic,,,\nA2,B,5,,,,x,\nA3,C,5,,,,5,3\nA4,D,5,,supplier,,,\n").preview
      expect(result.rows.map(&:action)).to eq(%i[error error error error])
      expect(commerce::Product.count).to eq(0)
    end

    it "the sample sheet carries the new columns" do
      expect(ParallexCms::Commerce::CatalogImport.template_csv.lines.first).to include("supply", "lead_days_min", "lead_days_max")
    end
  end
end
