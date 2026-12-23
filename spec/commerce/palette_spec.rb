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
    def map!(name, *sources, state: "stock", hex: nil)
      color = commerce::PaletteColor.find_by!(name: name)
      sources.each { |source| expect(color.set_source(source, state, hex)).to be_nil }
    end

    before do
      map!("Black", "PLA", "PETG", "ABS", "ASA")
      map!("Walnut", "PLA")
      map!("Oak", "PLA")
      map!("Pink", "PLA", "PETG")
      map!("Navy", "PLA", "PETG", "ABS", "ASA")
    end

    it "is left out of a filtered list until it is mapped, but still shows in an unfiltered one" do
      commerce::PaletteColor.create!(name: "Teal", hex: "#008080", position: 20)
      expect(commerce::PaletteColor.find_by!(name: "Teal").available_in?("PLA")).to be(false)
      expect(make("Base color: @palette/PLA").personalization_choice_lists.first["values"]).not_to include("Teal")
      expect(make("Base color: @palette", name: "All colors").personalization_choice_lists.first["values"]).to include("Teal")
    end

    it "works with a maker's name as well as a material" do
      commerce::PaletteColor.find_by!(name: "Pink").set_source("Gabor")
      commerce::PaletteColor.find_by!(name: "Pink").set_source("Envy")
      commerce::PaletteColor.find_by!(name: "Navy").set_source("Envy")
      expect(make("Color: @palette/Gabor").personalization_choice_lists.first["values"]).to eq(%w[Pink])
      expect(make("Color: @palette/Envy", name: "Envy wig").personalization_choice_lists.first["values"]).to eq(%w[Navy Pink])
    end

    it "ignores capitals and stray spaces in the name of the column" do
      expect(make("Base color: @palette/abs").personalization_choice_lists.first["values"]).to eq(%w[Black Navy])
      expect(commerce::PaletteColor.find_by!(name: "Pink").available_in?("  pla ")).to be(true)
    end

    it "lists every material or maker the shop has mapped, once, in the order first used" do
      expect(commerce::PaletteColor.sources).to eq(%w[PLA PETG ABS ASA])
    end

    it "offers only the colors that come in the material the list names" do
      expect(make("Base color: @palette/PETG").personalization_choice_lists.first["values"]).to eq(%w[Black Navy Pink])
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

    describe "in stock or special order" do
      before { map!("Navy", "ASA", state: "special") }

      it "keeps a special-order color on offer and says which ones they are" do
        list = make("Color: @palette/ASA").personalization_choice_lists.first
        expect(list["values"]).to eq(%w[Black Navy])
        expect(list["special"]).to eq(%w[Navy])
        expect(commerce::PaletteColor.find_by!(name: "Navy").availability_in("ASA")).to eq("special")
        expect(commerce::PaletteColor.find_by!(name: "Black").availability_in("ASA")).to eq("stock")
        expect(commerce::PaletteColor.find_by!(name: "Pink").availability_in("ASA")).to be_nil
      end

      it "says nothing about special orders when every color in the list is on the shelf" do
        expect(make("Color: @palette/PLA", name: "On the shelf").personalization_choice_lists.first).not_to have_key("special")
      end

      it "keeps a special-order color out of the cart, because it becomes a quote" do
        item = line(make("Color: @palette/ASA"), { "Color" => "Navy" })
        expect(item).not_to be_valid
        expect(item.errors.full_messages.join).to include("special order")
      end
    end

    describe "the shade a color really is" do
      it "uses the color's own shade unless the source gives its own" do
        navy = commerce::PaletteColor.find_by!(name: "Navy")
        navy.set_source("PETG", "stock", "#1a2a6c")
        navy.reload
        expect(navy.shade_for("PETG")).to eq("#1a2a6c")
        expect(navy.shade_for("PLA")).to eq("#21305c")
        expect(navy.shade_for("Unknown")).to eq("#21305c")
      end

      it "paints a filtered list's swatches with that source's shade, and an unfiltered list with the color's own" do
        commerce::PaletteColor.find_by!(name: "Navy").set_source("PETG", "stock", "#1a2a6c")
        expect(make("Color: @palette/PETG").personalization_choice_lists.first["swatches"]["Navy"]).to eq("#1a2a6c")
        expect(make("Color: @palette/PLA", name: "PLA coaster").personalization_choice_lists.first["swatches"]["Navy"]).to eq("#21305c")
        expect(make("Color: @palette", name: "Any").personalization_choice_lists.first["swatches"]["Navy"]).to eq("#21305c")
      end

      it "tidies a shade typed without the hash and refuses one that is not a color" do
        pink = commerce::PaletteColor.find_by!(name: "Pink")
        expect(pink.set_source("PLA", "stock", "FF66AA")).to be_nil
        expect(pink.reload.shade_for("PLA")).to eq("#ff66aa")
        expect(pink.set_source("PLA", "stock", "pinkish")).to include("Hex")
        expect(pink.reload.shade_for("PLA")).to eq("#ff66aa")
      end
    end

    describe "saving the owner's map" do
      def cell(state, hex = "")
        { "state" => state, "hex" => hex }
      end

      let(:ids) { commerce::PaletteColor.pluck(:name, :id).to_h }

      it "sets a state per box, clears the blank ones, and leaves columns that were not shown alone" do
        cells = {
          ids["Black"].to_s => { "0" => cell("stock"), "1" => cell("special", "#111111"), "2" => cell("") },
          ids["Navy"].to_s => { "0" => cell(""), "1" => cell("stock"), "2" => cell("special") }
        }
        expect(commerce::PaletteColor.apply_map(cells, %w[PLA PETG ABS])).to eq([])
        black = commerce::PaletteColor.find_by!(name: "Black")
        expect(black.availability_in("PLA")).to eq("stock")
        expect(black.availability_in("PETG")).to eq("special")
        expect(black.shade_for("PETG")).to eq("#111111")
        expect(black.available_in?("ABS")).to be(false)
        expect(black.availability_in("ASA")).to eq("stock")
        navy = commerce::PaletteColor.find_by!(name: "Navy")
        expect(navy.available_in?("PLA")).to be(false)
        expect(navy.availability_in("ABS")).to eq("special")
      end

      it "treats a color with no cells as not offered in the columns shown" do
        commerce::PaletteColor.apply_map({}, %w[PLA])
        expect(commerce::PaletteColor.find_by!(name: "Pink").available_in?("PLA")).to be(false)
        expect(commerce::PaletteColor.find_by!(name: "Pink").available_in?("PETG")).to be(true)
      end

      it "adds a new column" do
        cells = { ids["Pink"].to_s => { "0" => cell("stock"), "1" => cell("stock", "#ff99cc") } }
        commerce::PaletteColor.apply_map(cells, %w[PLA Gabor])
        expect(commerce::PaletteColor.find_by!(name: "Pink").availability_in("Gabor")).to eq("stock")
        expect(commerce::PaletteColor.sources).to include("Gabor")
      end

      it "keeps going when one shade is wrong and says which one" do
        cells = { ids["Pink"].to_s => { "0" => cell("stock", "nope") }, ids["Oak"].to_s => { "0" => cell("special") } }
        problems = commerce::PaletteColor.apply_map(cells, %w[Envy])
        expect(problems.size).to eq(1)
        expect(problems.first).to start_with("Pink in Envy:")
        expect(commerce::PaletteColor.find_by!(name: "Pink").available_in?("Envy")).to be(false)
        expect(commerce::PaletteColor.find_by!(name: "Oak").availability_in("Envy")).to eq("special")
      end

      it "removes a color's map with the color" do
        count = commerce::PaletteEntry.count
        commerce::PaletteColor.find_by!(name: "Walnut").destroy
        expect(commerce::PaletteEntry.count).to eq(count - 1)
      end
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
