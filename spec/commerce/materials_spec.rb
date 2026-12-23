# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe "the materials a product is offered in" do
  let(:commerce) { ParallexCms::Commerce }

  before do
    {
      "Black" => "#1f1f22", "Navy" => "#21305c", "Pink" => "#f06fa8", "White" => "#f4f2ec"
    }.each_with_index { |(name, hex), i| commerce::PaletteColor.create!(name: name, hex: hex, position: i) }

    color = ->(name) { commerce::PaletteColor.find_by!(name: name) }
    %w[Black Navy Pink].each { |name| color.(name).set_source("PLA") }
    %w[Black Navy].each { |name| color.(name).set_source("PETG") }
    color.("White").set_source("ASA", "stock")
    %w[Black Navy].each { |name| color.(name).set_source("ASA", "special") }
  end

  def make(materials, **attrs)
    commerce::Product.create!({ name: "Duck cover", price_dollars: "30", personalization: "choices",
                                personalization_choices_text: "Color: @palette", materials_text: materials }.merge(attrs))
  end

  def line(product, picks)
    variant = product.variants.create!(stock_quantity: 5)
    commerce::Cart.create!.cart_items.build(variant: variant, quantity: 1, personalization_choices: picks)
  end

  describe "what the owner writes" do
    it "reads one material per line with its note, ignoring blanks and repeats" do
      product = make("PLA: Our pick for Virginia\n\nPETG: Made for Tampa\npla: again\nASA")
      expect(product.material_names).to eq(%w[PLA PETG ASA])
      expect(product.material_options.first["note"]).to eq("Our pick for Virginia")
      expect(product.material_options.last["note"]).to eq("")
      expect(product.materials_text).to eq("PLA: Our pick for Virginia\nPETG: Made for Tampa\nASA")
    end

    it "keeps a note that has a colon in it" do
      expect(make("PETG: Warm places: Tampa, Miami").material_options.first["note"]).to eq("Warm places: Tampa, Miami")
    end

    it "refuses more than eight materials, a very long name or a very long note" do
      expect { make((1..9).map { |n| "M#{n}" }.join("\n")) }.to raise_error(ActiveRecord::RecordInvalid)
      expect { make("x" * 41) }.to raise_error(ActiveRecord::RecordInvalid)
      expect { make("PLA: #{'x' * 301}") }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it "offers no materials by default" do
      product = make("")
      expect(product.offers_materials?).to be(false)
      expect(product.chooses_material?).to be(false)
    end

    it "makes a buyer choose only when there is more than one" do
      expect(make("PLA").chooses_material?).to be(false)
      expect(make("PLA\nPETG", name: "Two").chooses_material?).to be(true)
    end

    it "finds a material whatever the capitals, and refuses one that is not offered" do
      product = make("PLA\nPETG")
      expect(product.material_for(" petg ")).to eq("PETG")
      expect(product.material_for("Resin")).to be_nil
      expect(product.material_for(nil)).to be_nil
    end

    it "answers with the only material when there is just one" do
      expect(make("PLA").material_for(nil)).to eq("PLA")
    end
  end

  describe "colors for the material the buyer picked" do
    it "narrows an unfiltered palette list to that material" do
      product = make("PLA\nPETG\nASA")
      expect(product.personalization_choice_lists(material: "PLA").first["values"]).to eq(%w[Black Navy Pink])
      expect(product.personalization_choice_lists(material: "PETG").first["values"]).to eq(%w[Black Navy])
      expect(product.personalization_choice_lists(material: "ASA").first["values"]).to eq(%w[Black Navy White])
    end

    it "shows every color when no material has been picked yet" do
      expect(make("PLA\nPETG").personalization_choice_lists.first["values"].size).to eq(4)
    end

    it "lets a list that names its own material keep it" do
      product = make("PLA\nPETG", personalization_choices_text: "Color: @palette/PLA")
      expect(product.personalization_choice_lists(material: "PETG").first["values"]).to eq(%w[Black Navy Pink])
    end
  end

  describe "in the cart" do
    it "needs a material when the product offers more than one" do
      item = line(make("PLA\nPETG"), { "Color" => "Navy" })
      expect(item).not_to be_valid
      expect(item.errors.full_messages.join).to include("Choose Material")
    end

    it "refuses a material the product does not offer" do
      item = line(make("PLA\nPETG"), { "Material" => "Resin", "Color" => "Navy" })
      expect(item).not_to be_valid
    end

    it "accepts a color that comes in the chosen material and refuses one that does not" do
      product = make("PLA\nPETG")
      expect(line(product, { "Material" => "PETG", "Color" => "Navy" })).to be_valid
      expect(line(product, { "Material" => "PETG", "Color" => "Pink" })).not_to be_valid
      expect(line(product, { "Material" => "PLA", "Color" => "Pink" })).to be_valid
    end

    it "records the material on the line, and it shows in the summary" do
      item = line(make("PLA\nPETG"), { "material" => "x", "Material" => "petg", "Color" => "Black" })
      item.save!
      expect(item.reload.material).to eq("PETG")
      expect(item.personalization_summary).to include("Material: PETG")
    end

    it "records the only material without asking" do
      item = line(make("PLA"), { "Color" => "Pink" })
      item.save!
      expect(item.reload.personalization_choices).to include("Material" => "PLA")
    end

    it "records the only material on a product with nothing else to pick" do
      product = commerce::Product.create!(name: "Watch stand", price_dollars: "20", materials_text: "PLA")
      item = line(product, {})
      item.save!
      expect(item.reload.personalization_choices).to eq("Material" => "PLA")
    end

    it "leaves a product with no materials alone" do
      item = line(make(""), { "Color" => "Pink" })
      item.save!
      expect(item.reload.personalization_choices).to eq("Color" => "Pink")
    end
  end

  describe "special orders" do
    let(:product) { make("PLA\nPETG\nASA") }

    it "names the picks the shop has to order in" do
      expect(product.special_order_picks({ "Color" => "Navy" }, "ASA")).to eq(["Color: Navy"])
      expect(product.special_order_picks({ "Color" => "White" }, "ASA")).to eq([])
      expect(product.special_order_picks({ "Color" => "Navy" }, "PLA")).to eq([])
    end

    it "keeps a special-order pick out of the cart" do
      item = line(product, { "Material" => "ASA", "Color" => "Navy" })
      expect(item).not_to be_valid
      expect(item.special_order_picks).to eq(["Color: Navy"])
      expect(item.errors.full_messages.join).to include("request a quote")
    end

    it "lets a stocked pick in the same material into the cart" do
      item = line(product, { "Material" => "ASA", "Color" => "White" })
      expect(item).to be_valid
      expect(item.special_order_picks).to eq([])
    end
  end

  describe "the quote request" do
    def attributes(**extra)
      { name: "Pat Buyer", email: "pat@example.test", phone: "703-555-0142", item: "Duck cover" }.merge(extra)
    end

    it "needs a phone number, so the owner can call about the quote" do
      request = commerce::QuoteRequest.new(attributes(phone: ""))
      expect(request).not_to be_valid
      expect(request.errors[:phone].join).to include("needed")
    end

    it "refuses something that is not a phone number" do
      expect(commerce::QuoteRequest.new(attributes(phone: "call me"))).not_to be_valid
      expect(commerce::QuoteRequest.new(attributes(phone: "12345"))).not_to be_valid
      expect(commerce::QuoteRequest.new(attributes(phone: "+1 (703) 555-0142"))).to be_valid
    end

    it "keeps the material and the product it came from" do
      product = make("PLA\nPETG")
      request = commerce::QuoteRequest.create!(attributes(material: " PETG ", product_id: product.id))
      expect(request.reload.material).to eq("PETG")
      expect(request.product).to eq(product)
    end

    it "does not hold up an older request that has no phone number" do
      request = commerce::QuoteRequest.create!(attributes)
      request.update_columns(phone: nil)
      expect(request.reload.update(status: :quoted)).to be(true)
    end

    it "lists only the form's fields that this shop has columns for" do
      expect(commerce::QuoteRequest.fields_for(commerce::QuoteRequest::FIELDS)).to include(:phone, :material, :product_id)
      expect(commerce::QuoteRequest.fields_for(%i[phone nonsense])).to eq(%i[phone])
    end
  end

  describe "the upgrade" do
    it "is safe to run on a shop that already has the columns" do
      expect { 2.times { AddMaterialsAndQuoteContactToParallexCmsCommerce.new.up } }.not_to raise_error
      expect(commerce::Product.column_names).to include("materials_offered")
    end
  end
end
