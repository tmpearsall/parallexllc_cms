# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe "Free-form product options" do
  let(:commerce) { ParallexCms::Commerce }
  let(:product) { commerce::Product.create!(name: "Coaster", price_dollars: "6.99", made_to_order: true) }

  it "keeps whatever the shop calls its choices, in order" do
    variant = product.variants.create!(option1_name: "Material", option1_value: "PETG", option2_name: "Size", option2_value: "4 in")
    expect(variant.reload.options).to eq("Material" => "PETG", "Size" => "4 in")
    expect(variant.label).to eq("PETG / 4 in")
  end

  it "reads the form fields back from the stored options" do
    variant = product.variants.create!(options: { "Color" => "Red", "Length" => "14 in" })
    expect([variant.option1_name, variant.option1_value, variant.option2_name, variant.option2_value]).to eq(["Color", "Red", "Length", "14 in"])
  end

  it "changes one choice and keeps the rest" do
    variant = product.variants.create!(options: { "Color" => "Red", "Size" => "S" })
    variant.update!(option2_value: "L")
    expect(variant.reload.options).to eq("Color" => "Red", "Size" => "L")
  end

  it "needs a name for every value" do
    variant = product.variants.build(option1_value: "Red")
    expect(variant).not_to be_valid
    expect(variant.errors.full_messages.join).to include("name")
  end

  it "allows a product with only one way to buy it" do
    variant = product.variants.create!(option1_name: "", option1_value: "")
    expect(variant.options).to eq({})
    expect(variant.label).to be_nil
  end

  it "reads options from the catalog sheet under any names" do
    csv = "sku,product_name,price,option1_name,option1_value,option2_name,option2_value,stock,supply\n" \
          "P1,Duck cover,25.00,Material,PLA,Color,Red,,made_to_order\n"
    require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/catalog_import", __dir__)
    commerce::CatalogImport.new(csv).apply!
    expect(commerce::Variant.find_by!(sku: "P1").options).to eq("Material" => "PLA", "Color" => "Red")
  end
end
