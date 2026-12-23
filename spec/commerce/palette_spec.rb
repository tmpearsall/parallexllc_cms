# frozen_string_literal: true

require "support/commerce_db"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/catalog_import", __dir__)

RSpec.describe "the shop's color palette" do
  let(:commerce) { ParallexCms::Commerce }
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  before do
    {
      "Black" => ["#1f1f22", "Colors"], "Navy" => ["#21305c", "Colors"], "Pink" => ["#f06fa8", "Colors"],
      "Walnut" => ["#5a3b28", "Woods"], "Oak" => ["#c19a5b", "Woods"]
    }.each_with_index { |(name, (hex, group)), i| commerce::PaletteColor.create!(name: name, hex: hex, group_name: group, position: i) }
  end

  def make(lists, **attrs)
    commerce::Product.create!({ name: "Coaster", price_dollars: "7", personalization: "choices", personalization_choices_text: lists }.merge(attrs))
  end

  def line(product, picks)
    variant = product.variants.create!(stock_quantity: 5)
    commerce::Cart.create!.cart_items.build(variant: variant, quantity: 1, personalization_choices: picks)
  end

  describe "a color" do
    it "needs a name that is not already used, whatever the capitals" do
      expect(commerce::PaletteColor.new(name: "black", hex: "#000000")).not_to be_valid
      expect(commerce::PaletteColor.new(name: "", hex: "#000000")).not_to be_valid
    end

    it "needs a real color, and tidies what was typed" do
      expect(commerce::PaletteColor.new(name: "Teal", hex: "teal")).not_to be_valid
      color = commerce::PaletteColor.create!(name: "  Electric   blue ", hex: "1F6BFF", group_name: " ")
      expect([color.name, color.hex, color.group_name]).to eq(["Electric blue", "#1f6bff", "Colors"])
    end
  end

  describe "a product's list that says @palette" do
    it "offers every color in use, in the shop's order, with a swatch for each" do
      list = make("Base color: @palette").personalization_choice_lists.first
      expect(list["values"]).to eq(%w[Black Navy Pink Walnut Oak])
      expect(list["swatches"]).to include("Navy" => "#21305c", "Walnut" => "#5a3b28")
    end

    it "offers just one group when it names one" do
      list = make("Base color: @palette:Woods").personalization_choice_lists.first
      expect(list["values"]).to eq(%w[Walnut Oak])
    end

    it "keeps the @palette wording for the owner to edit" do
      expect(make("Base color: @palette; Trim color: @palette:Woods").personalization_choices_text).to eq("Base color: @palette\nTrim color: @palette:Woods")
    end

    it "mixes with ordinary lists" do
      lists = make("Base color: @palette; Material: PLA | PETG | ABS | ASA").personalization_choice_lists
      expect(lists.map { |l| l["values"].size }).to eq([5, 4])
      expect(lists.last).not_to have_key("swatches")
    end

    it "drops a color the shop has switched off, on every product at once" do
      product = make("Base color: @palette")
      commerce::PaletteColor.find_by!(name: "Pink").update!(active: false)
      expect(product.personalization_choice_lists.first["values"]).to eq(%w[Black Navy Walnut Oak])
    end

    it "picks up a color added later" do
      product = make("Base color: @palette")
      commerce::PaletteColor.create!(name: "Electric blue", hex: "#1f6bff", position: 9)
      expect(product.personalization_choice_lists.first["values"]).to include("Electric blue")
    end
  end

  describe "which materials a color comes in" do
    before do
      commerce::PaletteColor.find_by!(name: "Black").update!(materials: "PLA, PETG, ABS, ASA")
      commerce::PaletteColor.find_by!(name: "Walnut").update!(materials: "PLA")
      commerce::PaletteColor.find_by!(name: "Oak").update!(materials: "pla")
      commerce::PaletteColor.find_by!(name: "Pink").update!(materials: " PLA , PETG ")
      commerce::PaletteColor.find_by!(name: "Navy").update!(materials: "PLA | PETG | ABS | ASA")
    end

    it "tidies what was typed into a plain list" do
      expect(commerce::PaletteColor.find_by!(name: "Pink").materials_list).to eq(%w[PLA PETG])
      expect(commerce::PaletteColor.find_by!(name: "Navy").materials).to eq("PLA, PETG, ABS, ASA")
    end

    it "is left out of a filtered list until it is mapped, but still shows in an unfiltered one" do
      commerce::PaletteColor.create!(name: "Teal", hex: "#008080", position: 20)
      expect(commerce::PaletteColor.find_by!(name: "Teal").available_in?("PLA")).to be(false)
      expect(make("Base color: @palette/PLA").personalization_choice_lists.first["values"]).not_to include("Teal")
      expect(make("Base color: @palette", name: "All colors").personalization_choice_lists.first["values"]).to include("Teal")
    end

    it "works with a maker's name as well as a material" do
      commerce::PaletteColor.find_by!(name: "Pink").update!(materials: "Gabor, Envy")
      commerce::PaletteColor.find_by!(name: "Navy").update!(materials: "Envy")
      expect(make("Color: @palette/Gabor").personalization_choice_lists.first["values"]).to eq(%w[Pink])
      expect(make("Color: @palette/Envy", name: "Envy wig").personalization_choice_lists.first["values"]).to eq(%w[Navy Pink])
    end

    it "lists every material or maker the shop has mapped, once, in the order first seen" do
      expect(commerce::PaletteColor.sources).to eq(%w[PLA PETG ABS ASA])
    end

    it "saves the owner's map: ticks set a source, unticks clear it, and only shown columns change" do
      ids = commerce::PaletteColor.pluck(:name, :id).to_h
      map = { ids["Black"].to_s => %w[PLA PETG], ids["Navy"].to_s => %w[abs], ids["Pink"].to_s => [] }
      commerce::PaletteColor.apply_map(map, %w[PLA PETG ABS ASA])
      expect(commerce::PaletteColor.find_by!(name: "Black").materials_list).to eq(%w[PLA PETG])
      expect(commerce::PaletteColor.find_by!(name: "Navy").materials_list).to eq(%w[ABS])
      expect(commerce::PaletteColor.find_by!(name: "Pink").materials_list).to eq([])
      expect(commerce::PaletteColor.find_by!(name: "Walnut").materials_list).to eq([])
    end

    it "adds a new column from the map" do
      id = commerce::PaletteColor.find_by!(name: "Pink").id.to_s
      commerce::PaletteColor.apply_map({ id => %w[PLA Gabor] }, %w[PLA Gabor])
      expect(commerce::PaletteColor.find_by!(name: "Pink").materials_list).to eq(%w[PLA Gabor])
      expect(commerce::PaletteColor.sources).to include("Gabor")
    end

    it "offers only the colors that come in the material the list names" do
      names = make("Base color: @palette/PETG").personalization_choice_lists.first["values"]
      expect(names).to eq(%w[Black Navy Pink])
    end

    it "ignores capitals in the material" do
      expect(make("Base color: @palette/abs").personalization_choice_lists.first["values"]).to eq(%w[Black Navy])
    end

    it "combines a group and a material" do
      expect(make("Base color: @palette:Woods/PLA").personalization_choice_lists.first["values"]).to eq(%w[Walnut Oak])
      expect(make("Base color: @palette:Woods/PETG", name: "Woods in PETG").personalization_choice_lists.first["values"]).to eq([])
    end

    it "still offers every color in use when no material is named" do
      expect(make("Base color: @palette").personalization_choice_lists.first["values"].size).to eq(5)
    end

    it "refuses a color that does not come in the product's material" do
      product = make("Base color: @palette/PETG")
      expect(line(product, { "Base color" => "Pink" })).to be_valid
      expect(line(product, { "Base color" => "Walnut" })).not_to be_valid
    end
  end

  describe "what a buyer may pick" do
    it "accepts a color from the palette and refuses one that is not" do
      product = make("Base color: @palette")
      expect(line(product, { "Base color" => "Navy" })).to be_valid
      expect(line(product, { "Base color" => "Hot green" })).not_to be_valid
    end

    it "refuses a color that was switched off" do
      product = make("Base color: @palette")
      commerce::PaletteColor.find_by!(name: "Navy").update!(active: false)
      expect(line(product, { "Base color" => "Navy" })).not_to be_valid
    end

    it "limits a woods-only list to the woods" do
      product = make("Base color: @palette:Woods")
      expect(line(product, { "Base color" => "Walnut" })).to be_valid
      expect(line(product, { "Base color" => "Navy" })).not_to be_valid
    end
  end

  describe "the catalog import" do
    it "accepts @palette in the choices column" do
      csv = "sku,product_name,price,personalization,choices\nc1,Coaster,6.99,choices,Base color: @palette; Trim color: @palette:Woods\n"
      import = commerce::CatalogImport.new(csv)
      expect(import.preview.fatal).to be_nil
      expect(import.preview.errors?).to be(false)
      import.apply!
      expect(commerce::Product.find_by!(name: "Coaster").personalization_choice_lists.map { |l| l["values"].size }).to eq([5, 2])
    end
  end

  describe "the upgrade" do
    it "is safe to run on a shop that already has the table" do
      Object.class_eval(ERB.new(File.read(File.join(templates, "add_color_palette.rb.tt"))).result)
      expect { AddColorPaletteToParallexCmsCommerce.new.up }.not_to raise_error
      expect(commerce::PaletteColor.count).to eq(5)
    end
  end
end
