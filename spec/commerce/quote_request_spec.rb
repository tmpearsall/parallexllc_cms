# frozen_string_literal: true

require "support/commerce_db"
require "erb"

RSpec.describe ParallexCms::Commerce::QuoteRequest do
  let(:templates) { File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce/templates", __dir__) }

  def valid_attributes(**extra)
    { name: "Pat Buyer", email: "pat@example.test", phone: "703-555-0142", item: "Coasters with our logo" }.merge(extra)
  end

  def build(**extra)
    described_class.new(valid_attributes(**extra))
  end

  it "saves with only a name, an email, a phone number and what is wanted, and starts as New" do
    request = described_class.create!(valid_attributes)
    expect(request).to be_received
    expect(request.status_label).to eq("New")
  end

  it "keeps everything a buyer can give" do
    request = described_class.create!(
      valid_attributes(organization: "Delta chapter", quantity: 200, color_count: 2, colors: "red and white",
                       needed_by: Date.current + 30, details: "Hex logo, one side")
    )
    expect(request.reload.quantity).to eq(200)
    expect(request.asker).to eq("Pat Buyer (Delta chapter)")
  end

  it "shows just the name when there is no organization" do
    expect(build.asker).to eq("Pat Buyer")
  end

  it "trims spaces and treats blanks as missing" do
    request = build(name: "  Pat Buyer  ", organization: "   ")
    request.valid?
    expect(request.name).to eq("Pat Buyer")
    expect(request.organization).to be_nil
  end

  describe "refuses" do
    it "a missing name, email or item" do
      %i[name email item].each do |field|
        request = build(field => "")
        expect(request).not_to be_valid
        expect(request.errors[field]).not_to be_empty
      end
    end

    it "an email that is not an email" do
      expect(build(email: "not an email")).not_to be_valid
      expect(build(email: "a@b")).to be_valid
    end

    it "a quantity of zero, a negative, a fraction, or a huge number" do
      [0, -5, 1.5, described_class::MAX_QUANTITY + 1].each do |bad|
        expect(build(quantity: bad)).not_to be_valid, "expected #{bad} to be refused"
      end
      expect(build(quantity: described_class::MAX_QUANTITY)).to be_valid
    end

    it "more colors than the shop can print" do
      expect(build(color_count: 0)).not_to be_valid
      expect(build(color_count: described_class::MAX_COLORS + 1)).not_to be_valid
      expect(build(color_count: described_class::MAX_COLORS)).to be_valid
    end

    it "a date that is already past, but only when the request is first made" do
      expect(build(needed_by: Date.current - 1)).not_to be_valid
      expect(build(needed_by: Date.current)).to be_valid
      request = described_class.create!(valid_attributes(needed_by: Date.current))
      request.update_columns(needed_by: Date.current - 10)
      expect(request.reload.update(status: :quoted)).to be(true)
    end

    it "text that is far too long" do
      expect(build(details: "x" * 4_001)).not_to be_valid
      expect(build(item: "x" * 201)).not_to be_valid
      expect(build(name: "x" * 121)).not_to be_valid
    end
  end

  describe ".open_requests" do
    it "holds new and quoted requests, not won or lost" do
      %i[received quoted won lost].each { |status| described_class.create!(valid_attributes(status: status)) }
      expect(described_class.open_requests.map(&:status)).to contain_exactly("received", "quoted")
    end
  end

  it "stores a quoted price in cents and refuses a negative one" do
    request = described_class.create!(valid_attributes(quoted_total_cents: 45_000))
    expect(request.reload.quoted_total_cents).to eq(45_000)
    expect(build(quoted_total_cents: -1)).not_to be_valid
  end

  describe "the upgrade migration" do
    it "creates the same table the install does, and can run twice" do
      installed = ActiveRecord::Base.connection.columns(:parallex_cms_commerce_quote_requests)
                                    .to_h { |c| [c.name, [c.type, c.null, c.default]] }

      ActiveRecord::Base.connection.drop_table(:parallex_cms_commerce_quote_requests)
      source = ERB.new(File.read(File.join(templates, "add_quote_requests.rb.tt"))).result
      Object.class_eval(source) unless Object.const_defined?(:AddQuoteRequestsToParallexCmsCommerce)
      2.times { AddQuoteRequestsToParallexCmsCommerce.new.up }
      2.times { AddMaterialsAndQuoteContactToParallexCmsCommerce.new.up }
      described_class.reset_column_information

      upgraded = ActiveRecord::Base.connection.columns(:parallex_cms_commerce_quote_requests)
                                   .to_h { |c| [c.name, [c.type, c.null, c.default]] }
      expect(upgraded).to eq(installed)
      expect(described_class.create!(valid_attributes)).to be_persisted
    end
  end
end
