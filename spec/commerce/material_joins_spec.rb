# frozen_string_literal: true

require "support/commerce_db"
require "erb"

RSpec.describe "Materials that join" do
  let(:commerce) { ParallexCms::Commerce }
  let(:join_class) { commerce::MaterialJoin }

  before do
    black = commerce::PaletteColor.create!(name: "Black", hex: "#1f1f22", position: 0)
    navy = commerce::PaletteColor.create!(name: "Navy", hex: "#21305c", position: 1)
    walnut = commerce::PaletteColor.create!(name: "Walnut", hex: "#5a3b28", group_name: "Woods", position: 2)
    [black, navy].each { |color| color.set_source("PLA", "stock", nil) }
    black.set_source("PETG", "stock", nil)
    walnut.set_source("Wood", "stock", nil)
  end

  def make(materials: "PLA\nPETG\nWood")
    commerce::Product.create!(name: "Cornucopia", price_dollars: "30", personalization: "choices",
                              personalization_choices_text: "Base color: @palette\nTop color: @palette", materials_text: materials)
  end

  def names(product, material, list)
    product.personalization_choice_lists(material: material)[list]["values"]
  end

  it "keeps every material to itself when no pair is listed" do
    product = make
    expect(names(product, "PLA", 1)).to eq(%w[Black Navy])
    expect(names(product, "Wood", 1)).to eq(%w[Walnut])
    expect(names(product, "PETG", 1)).to eq(%w[Black])
  end

  it "lets later parts use a material that joins with the one chosen, in either direction" do
    join_class.create!(source: "Wood", joins_with: "PLA")
    product = make
    expect(names(product, "PLA", 0)).to eq(%w[Black Navy]) # the first part is the chosen material
    expect(names(product, "PLA", 1)).to eq(%w[Black Navy Walnut])
    expect(names(product, "Wood", 1)).to eq(%w[Black Navy Walnut])
    expect(names(product, "PETG", 1)).to eq(%w[Black]) # PETG joins nothing else
  end

  it "does not offer a joined material the product does not offer" do
    join_class.create!(source: "Wood", joins_with: "PLA")
    product = make(materials: "PLA\nPETG")
    expect(names(product, "PLA", 1)).to eq(%w[Black Navy])
  end

  it "gives each color the shade from its own source" do
    commerce::PaletteColor.find_by!(name: "Walnut").set_source("Wood", "stock", "#4a2c1a")
    join_class.create!(source: "PLA", joins_with: "Wood")
    swatches = make.personalization_choice_lists(material: "PLA")[1]["swatches"]
    expect(swatches["Walnut"]).to eq("#4a2c1a")
    expect(swatches["Black"]).to eq("#1f1f22")
  end

  it "answers with partners in the owner's words, ignoring capitals" do
    join_class.create!(source: "Wood", joins_with: "PLA")
    expect(join_class.partners("pla")).to eq(["Wood"])
    expect(join_class.partners("WOOD")).to eq(["PLA"])
    expect(join_class.partners("PETG")).to eq([])
    expect(join_class.partners("")).to eq([])
  end

  it "refuses a material joined to itself, a blank, and a pair listed twice either way" do
    expect(join_class.new(source: "PLA", joins_with: "pla")).not_to be_valid
    expect(join_class.new(source: "", joins_with: "PLA")).not_to be_valid
    join_class.create!(source: "Wood", joins_with: "PLA")
    expect(join_class.new(source: "PLA", joins_with: "Wood")).not_to be_valid
  end

  it "lets a buyer put a joined color on a later part, and refuses one that is not allowed" do
    join_class.create!(source: "Wood", joins_with: "PLA")
    product = make
    variant = product.variants.create!(stock_quantity: 5)
    key = commerce::CartItem.material_key
    ok = commerce::Cart.create!.cart_items.build(variant: variant, quantity: 1,
                                                  personalization_choices: { key => "PLA", "Base color" => "Black", "Top color" => "Walnut" })
    expect(ok).to be_valid
    bad = commerce::Cart.create!.cart_items.build(variant: variant, quantity: 1,
                                                   personalization_choices: { key => "PETG", "Base color" => "Black", "Top color" => "Walnut" })
    expect(bad).not_to be_valid
  end

  it "registers the migration with install and upgrade, and can run twice" do
    dir = File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce", __dir__)
    expect(File.read("#{dir}/install_generator.rb")).to include("add_material_joins.rb.tt")
    expect(File.read("#{dir}/upgrade_generator.rb")).to include('"add_material_joins"')
    2.times { AddMaterialJoinsToParallexCmsCommerce.new.up }
  end
end
