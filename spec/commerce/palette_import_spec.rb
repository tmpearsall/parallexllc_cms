# frozen_string_literal: true

require "support/commerce_db"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/palette_import", __dir__)

RSpec.describe "loading colors and the color map from a spreadsheet" do
  let(:commerce) { ParallexCms::Commerce }
  let(:importer) { commerce::PaletteImport }

  def color(name) = commerce::PaletteColor.find_by!(name: name)

  let(:sheet) do
    <<~CSV
      color,hex,group,PLA,PETG,ASA
      Black,#1c1c1c,Colors,stock,stock,stock
      Navy,#1f3a93,Colors,stock,stock #213f8c,special #25408a
      Walnut,5c4033,Woods,stock,,
    CSV
  end

  describe "reading a sheet without saving" do
    it "says what would happen, and saves nothing" do
      result = importer.new(sheet).preview
      expect(result.fatal).to be_nil
      expect(result.sources).to eq(%w[PLA PETG ASA])
      expect(result.counts).to eq({ create: 3 })
      expect(commerce::PaletteColor.count).to eq(0)
    end

    it "says which colors exist already and how many boxes would change" do
      importer.new(sheet).apply!
      changed = sheet.sub("Walnut,5c4033,Woods,stock,,", "Walnut,,,stock,stock,")
      rows = importer.new(changed).preview.rows
      expect(rows.map(&:action)).to eq(%i[update update update])
      expect(rows.map(&:message)).to eq(["color kept, details updated; no box changes", "color kept, details updated; no box changes",
                                         "color kept, details updated; 1 box changes"])
    end

    it "points at each problem in plain words and leaves the good rows alone" do
      bad = <<~CSV
        color,hex,PLA
        Black,#1c1c1c,stock
        Teal,,stock
        Plum,#zzzzzz,stock
        Rose,#ff66aa,maybe
        ,#ffffff,stock
        Black,#000000,stock
      CSV
      rows = importer.new(bad).preview.rows
      expect(rows.map(&:action)).to eq(%i[create error error error error error])
      expect(rows[1].message).to match(/needs a hex shade/)
      expect(rows[2].message).to match(/#zzzzzz is not a color/)
      expect(rows[3].message).to match(/PLA: "maybe" is not understood/)
      expect(rows[4].message).to match(/no color name/)
      expect(rows[5].message).to match(/in the sheet twice/)
      expect(rows.map(&:line)).to eq([2, 3, 4, 5, 6, 7])
    end

    it "refuses a sheet it cannot use, with a reason" do
      expect(importer.new("name,hex\nA,#ffffff").preview.fatal).to be_nil # "name" means color
      expect(importer.new("shade,PLA\n#fff000,stock").preview.fatal).to match(/column called color/)
      expect(importer.new("color,hex\n").preview.fatal).to match(/no colors/)
      expect(importer.new("color,hex\n\"oops,#fff000").preview.fatal).to match(/could not be read/)
      many = "color,hex\n" + (1..501).map { |i| "C#{i},#ffffff" }.join("\n")
      expect(importer.new(many).preview.fatal).to match(/more than 500 colors/)
    end

    it "ignores a byte-order mark that spreadsheets add" do
      expect(importer.new("\uFEFFcolor,hex\nBlack,#000000").preview.counts).to eq({ create: 1 })
    end
  end

  describe "saving" do
    it "makes the colors, their groups, order and the whole map, shades included" do
      expect(importer.new(sheet).apply!).to eq({ create: 3, update: 0, boxes: 7 })
      expect(commerce::PaletteColor.in_order.pluck(:name)).to eq(%w[Black Navy Walnut])
      expect(color("Walnut").group_name).to eq("Woods")
      expect(color("Walnut").hex).to eq("#5c4033")
      expect(color("Navy").availability_in("PETG")).to eq("stock")
      expect(color("Navy").shade_for("PETG")).to eq("#213f8c")
      expect(color("Navy").availability_in("ASA")).to eq("special")
      expect(color("Navy").shade_for("PLA")).to eq("#1f3a93")
      expect(color("Walnut").available_in?("PETG")).to be(false)
      expect(commerce::PaletteColor.for_token("@palette/PETG").map(&:name)).to eq(%w[Black Navy])
    end

    it "changes nothing the second time" do
      importer.new(sheet).apply!
      expect(importer.new(sheet).apply!).to eq({ create: 0, update: 3, boxes: 0 })
      expect(commerce::PaletteColor.count).to eq(3)
      expect(commerce::PaletteEntry.count).to eq(7)
    end

    it "makes a column match the sheet: a blank box takes the color out" do
      importer.new(sheet).apply!
      importer.new("color,PLA,PETG\nBlack,stock,\nNavy,,stock\n").apply!
      expect(color("Black").available_in?("PETG")).to be(false)
      expect(color("Navy").available_in?("PLA")).to be(false)
      expect(color("Navy").available_in?("PETG")).to be(true)
    end

    it "leaves alone a column, and a color, that is not in the sheet" do
      importer.new(sheet).apply!
      importer.new("color,PLA\nBlack,\n").apply!
      expect(color("Black").available_in?("PLA")).to be(false)
      expect(color("Black").available_in?("ASA")).to be(true)
      expect(color("Navy").available_in?("PLA")).to be(true)
      expect(commerce::PaletteColor.count).to eq(3)
    end

    it "keeps an old color's shade and group when the sheet leaves them blank" do
      importer.new(sheet).apply!
      importer.new("color,hex,group,PLA\nWalnut,,,stock\n").apply!
      expect(color("Walnut").hex).to eq("#5c4033")
      expect(color("Walnut").group_name).to eq("Woods")
    end

    it "updates an old color's shade and group when the sheet gives them, whatever the capitals of its name" do
      importer.new(sheet).apply!
      importer.new("Color,Hex,Group\nwalnut,#6b4a36,Timber\n").apply!
      expect(commerce::PaletteColor.count).to eq(3)
      expect(color("Walnut").hex).to eq("#6b4a36")
      expect(color("Walnut").group_name).to eq("Timber")
    end

    it "uses the shop's own spelling of a material that is already mapped" do
      importer.new(sheet).apply!
      importer.new("color,pla\nWalnut,stock\nBlack,stock\n").apply!
      expect(commerce::PaletteColor.sources).to eq(%w[PLA PETG ASA])
    end

    it "accepts the words people write in a spreadsheet" do
      importer.new("color,hex,PLA,PETG,ASA,ABS\nGrey,#888888,Yes,In stock,Special order,No\n").apply!
      expect([color("Grey").availability_in("PLA"), color("Grey").availability_in("PETG"),
              color("Grey").availability_in("ASA"), color("Grey").availability_in("ABS")]).to eq(["stock", "stock", "special", nil])
    end

    it "takes a shade alone to mean in stock" do
      importer.new("color,hex,PLA\nGrey,#888888,#8a8a8a\n").apply!
      expect(color("Grey").availability_in("PLA")).to eq("stock")
      expect(color("Grey").shade_for("PLA")).to eq("#8a8a8a")
    end

    it "saves the good rows and skips the ones with problems" do
      result = importer.new("color,hex,PLA\nBlack,#1c1c1c,stock\nTeal,,stock\n").apply!
      expect(result).to eq({ create: 1, update: 0, boxes: 1 })
      expect(commerce::PaletteColor.pluck(:name)).to eq(["Black"])
    end

    it "gives back the reason when the sheet cannot be read" do
      result = importer.new("shade,PLA\n#fff000,stock").apply!
      expect(result.fatal).to match(/column called color/)
    end

    it "puts new colors after the ones the shop has" do
      commerce::PaletteColor.create!(name: "Old", hex: "#111111", position: 7)
      importer.new("color,hex\nNew,#222222\n").apply!
      expect(commerce::PaletteColor.in_order.pluck(:name)).to eq(%w[Old New])
    end
  end

  describe "taking the map out as a sheet" do
    it "writes a sheet that loads back to the same map" do
      importer.new(sheet).apply!
      exported = importer.export_csv
      expect(CSV.parse(exported, headers: true).headers).to eq(%w[color hex group PLA PETG ASA])
      expect(exported).to include("Navy,#1f3a93,Colors,stock,stock #213f8c,special #25408a")

      before = commerce::PaletteEntry.order(:id).map { |e| [e.palette_color_id, e.source, e.availability, e.hex] }
      expect(importer.new(exported).apply!).to eq({ create: 0, update: 3, boxes: 0 })
      expect(commerce::PaletteEntry.order(:id).map { |e| [e.palette_color_id, e.source, e.availability, e.hex] }).to eq(before)
    end

    it "gives just the headings when the shop has no colors yet" do
      expect(importer.export_csv).to eq("color,hex,group\n")
    end

    it "has a sample sheet that loads" do
      result = importer.new(importer.sample_csv).preview
      expect(result.errors?).to be(false)
      expect(result.counts).to eq({ create: 4 })
    end
  end
end
