# frozen_string_literal: true

require "support/commerce_db"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/catalog_import", __dir__)

RSpec.describe ParallexCms::Commerce::CatalogImport do
  let(:commerce) { ParallexCms::Commerce }
  let(:header) { "sku,product_name,brand,category,description,price,option1_name,option1_value,option2_name,option2_value,option3_name,option3_value,option_price,stock,order_type,supplier,active\n" }

  def import(rows, **options)
    described_class.new(header + rows, **options)
  end

  it "ships a sample sheet that reads cleanly" do
    result = described_class.new(described_class.template_csv).preview
    expect(result.errors?).to be(false)
    expect(result.counts).to eq(create: 4)
  end

  it "saves nothing when only previewing" do
    import("A1,Bob,,Lace,,100,Color,Black,Length,12 in,,,,3,stocked,,yes\n").preview
    expect(commerce::Product.count).to eq(0)
  end

  it "makes one product with an option per row" do
    counts = import("A1,Bob,Acme,Lace,Soft,100.50,Color,Black,Length,12 in,,,,3,stocked,,yes\nA2,Bob,,,,,Color,Brown,Length,14 in,,,120,2,stocked,,yes\n").apply!
    expect(counts[:create]).to eq(2)
    product = commerce::Product.find_by!(name: "Bob")
    expect(product.base_price_cents).to eq(10_050)
    expect(product.category).to eq("Lace")
    expect(product.variants.order(:sku).map { |v| [v.sku, v.stock_quantity, v.price_cents] }).to eq([["A1", 3, nil], ["A2", 2, 12_000]])
  end

  it "treats supplier rows as made to order with the supplier named, and ignores their stock" do
    import("S1,Long,,,,250,Color,Blonde,Length,20 in,,,,9,supplier,Acme Hair,yes\n").apply!
    product = commerce::Product.find_by!(name: "Long")
    expect(product).to be_supplier_ordered
    expect(product.variants.first.stock_quantity).to eq(0)
  end

  it "reports problems by line and leaves those rows out" do
    result = import("A1,,,,,100,,,,,,,,,stocked,,yes\nA2,Bob,,,,abc,,,,,,,,,stocked,,yes\nA3,Bob,,,,100,,,Length,,,,,,stocked,,yes\nA4,Bob,,,,100,,,,,,,,,supplier,,yes\nA5,Bob,,,,100,,,,,,,,,odd,,yes\nA6,Ok,,,,10,,,,,,,,1,stocked,,yes\n").preview
    expect(result.rows.map(&:action)).to eq(%i[error error error error error create])
    expect(result.rows.first.message).to include("Product name")
    expect(result.rows.first.line).to eq(2)
    counts = import("A1,,,,,100,,,,,,,,,stocked,,yes\nA6,Ok,,,,10,,,,,,,,1,stocked,,yes\n").apply!
    expect(counts[:create]).to eq(1)
  end

  it "needs a price on a new product's first row" do
    expect(import("A1,Bob,,,,,Color,Black,,,,,,3,stocked,,yes\n").preview.rows.first.message).to include("price is needed")
  end

  it "refuses a repeated item number in one sheet" do
    result = import("A1,Bob,,,,100,,,,,,,,1,stocked,,yes\nA1,Bob,,,,,,,,,,,,1,stocked,,yes\n").preview
    expect(result.rows.last.message).to include("used on line 2")
  end

  describe "loading the same sheet again" do
    let(:rows) { "A1,Bob,,,Soft,100,Color,Black,Length,12 in,,,,3,stocked,,yes\n" }

    before { import(rows).apply! }

    it "leaves existing items alone by default, so nothing is doubled" do
      counts = import(rows).apply!
      expect(counts[:create]).to eq(0)
      expect(commerce::Variant.where(sku: "A1").count).to eq(1)
    end

    it "updates price and stock only, never the product's own fields, when asked" do
      commerce::Product.find_by!(name: "Bob").update!(description: "Typed by the owner")
      import("A1,Bob,,,Sheet text,999,Color,Black,Length,12 in,,,150,8,stocked,,yes\n", update_existing: true).apply!
      variant = commerce::Variant.find_by!(sku: "A1")
      expect(variant.stock_quantity).to eq(8)
      expect(variant.price_cents).to eq(15_000)
      product = variant.product
      expect(product.description).to eq("Typed by the owner")
      expect(product.base_price_cents).to eq(10_000)
    end
  end

  it "explains a sheet that is not a catalog, or not a CSV" do
    expect(described_class.new("name,price\nBob,1\n").preview.fatal).to include("sku or product_name")
    expect(described_class.new(header).preview.fatal).to include("no rows")
    expect(described_class.new("a,\"b\nc").preview.fatal).to include("could not be read")
  end

  it "reads a sheet saved by Excel with a byte-order mark" do
    expect(described_class.new("\uFEFF" + header + "A1,Bob,,,,100,,,,,,,,1,stocked,,yes\n").preview.rows.first.action).to eq(:create)
  end
end
