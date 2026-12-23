# frozen_string_literal: true

require "support/commerce_db"
require "erb"

RSpec.describe "Shop wording settings" do
  let(:commerce) { ParallexCms::Commerce }
  let(:settings) { commerce::ShopSetting }

  def product(**attrs)
    commerce::Product.new({ name: "Wig", lead_days_min: 28, lead_days_max: 42, supply: "made_to_order" }.merge(attrs))
  end

  before { settings.delete_all }
  after { settings.reset_column_information }

  it "starts with plain, generic words" do
    expect(settings.quote_prompt).to eq("Need something not listed?")
    expect(settings.variant_label).to eq("Option")
    expect(settings.lead_time_unit).to eq("days")
  end

  it "tidies the words and keeps the label when blank" do
    settings.current.update!(quote_prompt: "  Want   a custom  piece? ", variant_label: " ")
    expect(settings.quote_prompt).to eq("Want a custom piece?")
    expect(settings.variant_label).to eq("Option")
  end

  it "lets an owner empty the quote line" do
    settings.current.update!(quote_prompt: "")
    expect(settings.quote_prompt).to be_blank
  end

  it "rejects an unknown lead time unit" do
    row = settings.current
    row.lead_time_unit = "fortnights"
    expect(row).not_to be_valid
  end

  describe "lead times" do
    it "reads in days by default" do
      expect(product.lead_time_text).to eq("Ready in 28 to 42 days")
    end

    it "reads in weeks when the owner picks weeks" do
      settings.current.update!(lead_time_unit: "weeks")
      expect(product.lead_time_text).to eq("Ready in 4 to 6 weeks")
      expect(product(lead_days_min: 7, lead_days_max: 7).lead_time_text).to eq("Ready in 1 week")
      expect(product(lead_days_min: 3, lead_days_max: 5).lead_time_text).to eq("Ready in 1 week")
      expect(product(lead_days_min: 0, lead_days_max: 0).lead_time_text).to eq("Ready the same day")
    end
  end

  it "keeps the old quote line for a shop that upgrades" do
    ActiveRecord::Base.connection.execute("DELETE FROM parallex_cms_commerce_shop_settings")
    ActiveRecord::Base.connection.remove_column :parallex_cms_commerce_shop_settings, :quote_prompt
    ActiveRecord::Base.connection.execute("INSERT INTO parallex_cms_commerce_shop_settings (shop_name, created_at, updated_at) VALUES ('Old', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
    AddShopWordingToParallexCmsCommerce.new.up
    settings.reset_column_information
    expect(settings.quote_prompt).to eq("More than two colors, a special order, or something not listed?")
    AddShopWordingToParallexCmsCommerce.new.up # twice is fine
  end

  it "registers the migration with install and upgrade" do
    dir = File.expand_path("../../engines/parallex_cms-commerce/lib/generators/parallex_cms/commerce", __dir__)
    expect(File.read("#{dir}/install_generator.rb")).to include("add_shop_wording.rb.tt")
    expect(File.read("#{dir}/upgrade_generator.rb")).to include('"add_shop_wording"')
  end
end
