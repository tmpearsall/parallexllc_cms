# frozen_string_literal: true

require "support/pages_db"
require "support/commerce_db"
require "action_view"
require "ostruct"

RSpec.describe "Business details" do
  let(:pages) { ParallexCms::Pages }
  let(:setting) { pages::Setting.current }
  let(:details) do
    { business_name: "Your Wig Shop", business_type: "Store", phone: "(703) 555-0100", street: "1 King St", city: "Leesburg",
      region: "VA", postal_code: "20176", area_served: "Leesburg and Loudoun County", hours_note: "Fittings by appointment." }
  end

  def open_tuesday_to_saturday
    %w[tue wed thu fri sat].each { |day| setting.public_send(:"hours_#{day}_opens=", "10:00"); setting.public_send(:"hours_#{day}_closes=", "17:30") }
  end

  it "has nothing to show until there is a name and a way to reach the business" do
    expect(setting.business_details?).to be(false)
    setting.update!(business_name: "Your Wig Shop")
    expect(setting.business_details?).to be(false)
    setting.update!(phone: "703-555-0100")
    expect(setting.business_details?).to be(true)
  end

  it "makes a dialable link from the phone" do
    setting.update!(details)
    expect(setting.phone_link).to eq("tel:7035550100")
  end

  it "writes the address on two lines" do
    setting.update!(details)
    expect(setting.address_lines).to eq(["1 King St", "Leesburg, VA 20176"])
  end

  it "shows hours in plain words, with closed days" do
    setting.update!(details)
    open_tuesday_to_saturday
    setting.save!
    lines = setting.hours_lines.to_h
    expect(lines["Tuesday"]).to eq("10 AM to 5:30 PM")
    expect(lines["Sunday"]).to eq("Closed")
    expect(lines["Monday"]).to eq("Closed")
  end

  it "needs both times for a day, in order" do
    setting.hours_mon_opens = "10:00"
    expect(setting).not_to be_valid
    expect(setting.errors.full_messages.join).to include("Monday")
    setting.hours_mon_closes = "09:00"
    expect(setting).not_to be_valid
    setting.hours_mon_closes = "18:00"
    expect(setting).to be_valid
  end

  it "forgets a day when both times are cleared" do
    setting.hours_mon_opens = "10:00"
    setting.hours_mon_closes = "18:00"
    setting.save!
    setting.hours_mon_opens = ""
    setting.hours_mon_closes = ""
    setting.save!
    expect(setting.reload.hours).to eq({})
  end

  it "refuses a business type it does not know" do
    setting.business_type = "Spaceship"
    expect(setting).not_to be_valid
  end

  describe "#local_business_json_ld" do
    it "gives search engines the name, phone, address, hours and area" do
      setting.update!(details)
      open_tuesday_to_saturday
      setting.save!
      data = setting.local_business_json_ld(url: "https://yourwigshop.test")
      expect(data).to include("@type" => "Store", "name" => "Your Wig Shop", "telephone" => "(703) 555-0100",
                              "url" => "https://yourwigshop.test", "areaServed" => "Leesburg and Loudoun County")
      expect(data["address"]).to eq("@type" => "PostalAddress", "streetAddress" => "1 King St", "addressLocality" => "Leesburg",
                                    "addressRegion" => "VA", "postalCode" => "20176", "addressCountry" => "US")
      expect(data["openingHoursSpecification"].size).to eq(5)
      expect(data["openingHoursSpecification"].first).to eq("@type" => "OpeningHoursSpecification", "dayOfWeek" => "Tuesday",
                                                           "opens" => "10:00", "closes" => "17:30")
    end

    it "leaves out what is not set, and cannot close the script tag" do
      setting.update!(business_name: "A </script> Shop", phone: "703-555-0100")
      data = setting.local_business_json_ld(url: "https://x.test")
      expect(data.keys).not_to include("address", "openingHoursSpecification", "areaServed")
      expect(setting.local_business_json_ld_text(url: "https://x.test")).not_to include("</script>")
    end
  end

  describe "when the site also has a shop" do
    it "uses the shop's name and phone until the owner types their own" do
      ParallexCms::Commerce::ShopSetting.create!(shop_name: "Shop Name", shop_phone: "703-555-0199")
      expect(setting.display_name).to eq("Shop Name")
      expect(setting.display_phone).to eq("703-555-0199")
      setting.update!(business_name: "Typed Name", phone: "703-555-0100")
      expect([setting.display_name, setting.display_phone]).to eq(["Typed Name", "703-555-0100"])
    end
  end

  describe ParallexCms::Pages::BusinessHelper do
    let(:view) do
      Class.new(ActionView::Base) { include ParallexCms::Pages::BusinessHelper }.with_empty_template_cache.new(ActionView::LookupContext.new([]), {}, nil)
    end

    before { allow(view).to receive(:request).and_return(OpenStruct.new(base_url: "https://yourwigshop.test")) }

    it "draws nothing before the owner has saved details" do
      expect(view.parallex_business_header).to eq("")
      expect(view.parallex_business_footer).to eq("")
      expect(view.parallex_local_business_jsonld).to be_nil
    end

    it "draws a call link, a footer with address and hours, and local-business data" do
      setting.update!(details)
      open_tuesday_to_saturday
      setting.save!
      expect(view.parallex_business_header).to include('href="tel:7035550100"', "Call us")
      footer = view.parallex_business_footer
      expect(footer).to include("Your Wig Shop", "1 King St", "Leesburg, VA 20176", "Tuesday: 10 AM to 5:30 PM", "Sunday: Closed",
                                "Fittings by appointment.", "Serving Leesburg and Loudoun County")
      expect(view.parallex_local_business_jsonld).to include('"@type":"Store"', "application/ld+json")
    end
  end
end
