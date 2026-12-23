# frozen_string_literal: true

require "support/commerce_db"
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/catalog_import", __dir__)
require File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce/order_lines", __dir__)

RSpec.describe "what a buyer can add to an item" do
  let(:commerce) { ParallexCms::Commerce }
  let(:lists) { "Base color: Tan | Brown | Black\nTrim color: White, Cream" }

  def make(**attrs)
    commerce::Product.create!({ name: "Coaster", price_dollars: "12" }.merge(attrs))
  end

  def line(product, **attrs)
    variant = product.variants.create!(stock_quantity: 5)
    commerce::Cart.create!.cart_items.build({ variant: variant, quantity: 1 }.merge(attrs))
  end

  describe "the product" do
    it "takes nothing by default" do
      expect(make.personalization).to eq("none")
    end

    it "reads an old product with only the on/off flag as a typed note" do
      expect(make(personalization_enabled: true).personalization).to eq("text")
    end

    it "labels the typed box with what the shop asks for, or a plain word" do
      expect(make(personalization: "text", personalization_prompt: "  Name for the coaster ").personalization_label).to eq("Name for the coaster")
      expect(make(personalization: "text").personalization_label).to eq("Personalization")
    end

    it "reads lists typed one per line, with | or commas between the things to pick" do
      product = make(personalization: "choices", personalization_choices_text: lists)
      expect(product.personalization_choice_lists).to eq(
        [{ "name" => "Base color", "values" => %w[Tan Brown Black] }, { "name" => "Trim color", "values" => %w[White Cream] }]
      )
      expect(product.personalization_choices_text).to eq("Base color: Tan | Brown | Black\nTrim color: White | Cream")
    end

    it "reads semicolons between lists too" do
      expect(commerce::Product.parse_choices("A: x | y; B: p, q").map { |l| l["name"] }).to eq(%w[A B])
    end

    it "refuses choices with no list, one thing to pick, a repeated name, or too many lists" do
      expect(commerce::Product.new(name: "A", personalization: "choices")).not_to be_valid
      expect(commerce::Product.new(name: "A", personalization: "choices", personalization_choices_text: "Color: Tan")).not_to be_valid
      expect(commerce::Product.new(name: "A", personalization: "choices", personalization_choices_text: "Color: a | b\ncolor: c | d")).not_to be_valid
      many = (1..5).map { |i| "L#{i}: a | b" }.join("\n")
      expect(commerce::Product.new(name: "A", personalization: "choices", personalization_choices_text: many)).not_to be_valid
    end

    it "refuses a kind it does not know" do
      expect(commerce::Product.new(name: "A", personalization: "magic")).not_to be_valid
    end

    it "keeps the old flag in step, and drops lists and a prompt that no longer apply" do
      product = make(personalization: "choices", personalization_choices_text: lists)
      expect(product.personalization_enabled).to be(true)
      product.update!(personalization: "none")
      expect(product.personalization_enabled).to be(false)
      expect(product.personalization_choices).to eq([])
    end
  end

  describe "a cart line" do
    let(:product) { make(personalization: "choices", personalization_choices_text: lists) }

    it "needs a pick from every list" do
      item = line(product, personalization_choices: { "Base color" => "Tan" })
      expect(item).not_to be_valid
      expect(item.errors.full_messages.join).to include("Choose Trim color")
    end

    it "accepts a pick from each list and reads it back" do
      item = line(product, personalization_choices: { "Base color" => "Tan", "Trim color" => "Cream" })
      expect(item).to be_valid
      expect(item.personalization_summary).to eq("Base color: Tan; Trim color: Cream")
    end

    it "refuses something that is not one of the choices" do
      item = line(product, personalization_choices: { "Base color" => "Purple", "Trim color" => "White" })
      expect(item).not_to be_valid
      expect(item.errors.full_messages.join).to include("Base color must be one of the choices")
    end

    it "drops anything that is not one of the product's lists" do
      item = line(product, personalization_choices: { "Base color" => "Tan", "Trim color" => "White", "Price" => "free" })
      item.valid?
      expect(item.personalization_choices.keys).to eq(["Base color", "Trim color"])
    end

    it "still needs the typed note for a text product, and shows it" do
      typed = make(name: "Plate", personalization: "text", personalization_prompt: "Name")
      expect(line(typed)).not_to be_valid
      item = line(typed, personalization_text: "Sam")
      expect(item).to be_valid
      expect(item.personalization_summary).to eq("Sam")
    end

    it "asks nothing of a product that takes nothing" do
      item = line(make(name: "Plain"))
      expect(item).to be_valid
      expect(item.personalization_summary).to eq("")
    end
  end

  it "copies the picks onto the order line, where they read back the same" do
    product = make(personalization: "choices", personalization_choices_text: lists)
    item = line(product, personalization_choices: { "Base color" => "Brown", "Trim color" => "White" })
    item.save!
    attributes = commerce::OrderLines.attributes_for(item)
    expect(attributes[:personalization_choices]).to eq("Base color" => "Brown", "Trim color" => "White")
    order = commerce::Order.create!(total_cents: 1200, status: "paid", customer_email: "buyer@example.test", stripe_checkout_session_id: "cs_1")
    expect(order.order_items.create!(attributes).personalization_summary).to eq("Base color: Brown; Trim color: White")
  end

  describe "the spreadsheet import" do
    let(:header) { "sku,product_name,price,personalization,personalization_prompt,choices\n" }

    def import(rows)
      commerce::CatalogImport.new(header + rows)
    end

    it "sets up a typed note and lists on new products" do
      import("A1,Plate,10,text,Name for the plate,\nA2,Coaster,12,choices,,\"Base color: Tan | Brown; Trim color: White | Cream\"\n").apply!
      plate = commerce::Product.find_by!(name: "Plate")
      expect([plate.personalization, plate.personalization_label]).to eq(["text", "Name for the plate"])
      coaster = commerce::Product.find_by!(name: "Coaster")
      expect(coaster.personalization_choice_lists.map { |l| l["name"] }).to eq(["Base color", "Trim color"])
    end

    it "marks a wrong kind, or choices that do not work, as an error" do
      result = import("B1,A,5,magic,,\nB2,B,5,choices,,\nB3,C,5,choices,,Color: only\n").preview
      expect(result.rows.map(&:action)).to eq(%i[error error error])
      expect(commerce::Product.count).to eq(0)
    end

    it "the sample sheet's coaster takes lists" do
      expect(commerce::CatalogImport.new(commerce::CatalogImport.template_csv).apply![:create]).to eq(4)
      expect(commerce::Product.find_by!(name: "Custom coaster").personalization).to eq("choices")
    end
  end

  describe "lists and a typed note together (both)" do
    let(:both) { make(name: "Name coaster", personalization: "both", personalization_prompt: "Name for the coaster", personalization_choices_text: lists) }

    it "keeps the lists and the prompt" do
      expect(both.personalization).to eq("both")
      expect(both.personalization_choice_lists.map { |l| l["name"] }).to eq(["Base color", "Trim color"])
      expect(both.personalization_label).to eq("Name for the coaster")
    end

    it "still refuses lists that do not work" do
      expect(commerce::Product.new(name: "A", personalization: "both")).not_to be_valid
      expect(commerce::Product.new(name: "A", personalization: "both", personalization_choices_text: "Color: Tan")).not_to be_valid
    end

    it "needs the name and a pick from every list" do
      expect(line(both, personalization_choices: { "Base color" => "Tan", "Trim color" => "White" })).not_to be_valid
      expect(line(both, personalization_text: "Sam", personalization_choices: { "Base color" => "Tan" })).not_to be_valid
      item = line(both, personalization_text: "Sam", personalization_choices: { "Base color" => "Tan", "Trim color" => "White" })
      expect(item).to be_valid
      expect(item.personalization_summary).to eq("Base color: Tan; Trim color: White; Sam")
    end

    it "loads from a spreadsheet row" do
      sheet = "sku,product_name,price,personalization,personalization_prompt,choices\n" \
              "C1,Name coaster,7,both,Name for the coaster,\"Base color: Tan | Brown; Trim color: White | Cream\"\n"
      commerce::CatalogImport.new(sheet).apply!
      product = commerce::Product.find_by!(name: "Name coaster")
      expect(product.personalization).to eq("both")
      expect(product.personalization_label).to eq("Name for the coaster")
      expect(product.personalization_choice_lists.size).to eq(2)
    end

    it "refuses a both row with no lists" do
      sheet = "sku,product_name,price,personalization,personalization_prompt,choices\nC2,Bad,7,both,Name,\n"
      expect(commerce::CatalogImport.new(sheet).preview.rows.map(&:action)).to eq([:error])
    end
  end
end
