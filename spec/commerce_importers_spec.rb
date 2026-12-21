# frozen_string_literal: true

require "spec_helper"
require_relative "support/commerce_db"

RSpec.describe ParallexCms::Commerce::Importers do
  let(:commerce) { ParallexCms::Commerce }

  def load_text(text)
    converted = described_class.convert(text)
    result = commerce::CatalogImport.new(converted.text).apply!
    [converted, result]
  end

  describe "a Shopify export" do
    let(:shopify) do
      <<~CSV
        Handle,Title,Body (HTML),Vendor,Type,Tags,Published,Option1 Name,Option1 Value,Option2 Name,Option2 Value,Variant SKU,Variant Grams,Variant Inventory Qty,Variant Price,Variant Taxable,Image Src,Status
        victoria,Victoria,<p>Soft &amp; light</p>,Acme,Lace front,"lace, soft",true,Color,Black,,,V-1,284,3,129.00,true,https://x.test/a.jpg,active
        victoria,,,,,,,Color,Brown,,,V-2,284,2,139.00,true,,
        victoria,,,,,,,,,,,,,,,,https://x.test/b.jpg,
        celine,Celine,<p>Look-alike</p>,Acme,Lace front,,true,Title,Default Title,,,V-1,300,4,149.00,false,,active
        coaster,Coaster,,,,,false,Title,Default Title,,,,,1,12.00,true,,draft
      CSV
    end

    it "is recognised, repeated item numbers are made unique, and it loads" do
      converted, result = load_text(shopify)
      expect(converted.source).to eq "Shopify"
      expect(converted.notes.join(" ")).to match(/V-1 was on more than one product \(victoria and celine\)/)
      expect(result).to include(create: 4)
      victoria = commerce::Product.find_by!(name: "Victoria")
      expect([victoria.brand, victoria.description, victoria.category, victoria.tags, victoria.weight_oz.to_f]).to eq ["Acme", "Soft & light", "Lace front", %w[lace soft], 10.02]
      expect(victoria.variants.map(&:label)).to eq %w[Black Brown]
      expect(victoria.variants.map(&:effective_price_cents)).to eq [12_900, 13_900]
      expect(victoria.variants.map(&:stock_quantity)).to eq [3, 2]
      celine = commerce::Product.find_by!(name: "Celine")
      expect([celine.taxable, celine.variants.first.sku, celine.variants.first.label]).to eq [false, "V-1-celine", nil]
      expect(commerce::Product.find_by!(name: "Coaster").active).to be false
      expect(commerce::Variant.find_by(sku: "coaster")).to be_present
    end
  end

  describe "a WooCommerce export" do
    let(:woo) do
      <<~CSV
        ID,Type,SKU,Name,Published,Description,Tax status,Stock,Weight (lbs),Categories,Tags,Parent,Attribute 1 name,Attribute 1 value(s),Regular price,Sale price
        10,simple,MUG-1,Mug,1,"<p>Big mug</p>",taxable,8,0.5,"Home > Kitchen, Gifts",gift,,,,15.00,12.00
        20,variable,,Hoodie,1,Warm,taxable,,,Clothing,,,Size,"S, M",,
        21,variation,HOOD-S,Hoodie S,1,,taxable,5,1,,,id:20,Size,S,40.00,
        22,variation,HOOD-M,Hoodie M,1,,taxable,2,1,,,id:20,Size,M,45.00,
        30,grouped,,Bundle,1,,,,,,,,,,,
      CSV
    end

    it "is recognised and loads simple and variable products" do
      converted, result = load_text(woo)
      expect(converted.source).to eq "WooCommerce"
      expect(converted.notes.join(" ")).to match(/1 grouped product left out/)
      expect(result).to include(create: 3)
      mug = commerce::Product.find_by!(name: "Mug")
      expect([mug.base_price_cents, mug.category, mug.weight_oz.to_f, mug.tags]).to eq [1200, "Home > Kitchen", 8.0, ["gift"]]
      hoodie = commerce::Product.find_by!(name: "Hoodie")
      expect(hoodie.variants.map(&:label)).to eq %w[S M]
      expect(hoodie.variants.map(&:effective_price_cents)).to eq [4000, 4500]
    end
  end

  it "leaves our own sheet alone" do
    ours = commerce::CatalogImport.template_csv
    converted = described_class.convert(ours)
    expect([converted.source, converted.text]).to eq [nil, ours]
  end
end
