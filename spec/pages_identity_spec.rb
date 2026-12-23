# frozen_string_literal: true

require "support/pages_db"
require "action_view"
require "erb"

RSpec.describe "Site identity" do
  let(:pages) { ParallexCms::Pages }
  let(:setting) { pages::Setting.current }

  # The helper as a layout sees it, with the picture library's files faked (Active Storage is not loaded here).
  let(:view) do
    Class.new do
      include ActionView::Helpers::TagHelper
      include ActionView::Helpers::UrlHelper
      include ActionView::Helpers::AssetTagHelper
      include ActionView::Helpers::OutputSafetyHelper
      include ParallexCms::Pages::IdentityHelper
      include ParallexCms::Pages::BusinessHelper

      attr_accessor :image_given

      def main_app = Struct.new(:x) { def url_for(file) = "/files/#{file.name}" }.new
      def content_for?(name) = name == :image && image_given
      def request = Struct.new(:base_url).new("https://shop.test")
      def output_buffer = (@output_buffer ||= ActionView::OutputBuffer.new)
      attr_writer :output_buffer
    end.new
  end

  def with_file(medium, name)
    file = Struct.new(:name) { def attached? = true }.new(name)
    allow(medium).to receive(:file).and_return(file)
    medium
  end

  def medium(name, alt: nil)
    with_file(pages::Medium.create!(title: name, alt_text: alt), name)
  end

  it "shows the business name at the top when there is no logo and no tagline" do
    setting.update!(business_name: "Parallex Prints")
    html = view.parallex_site_header
    expect(html).to include("<strong>Parallex Prints</strong>")
    expect(html).not_to include("site-tagline")
  end

  it "draws nothing until the owner sets something" do
    setting
    expect(view.parallex_site_header).to eq("")
    expect(view.parallex_site_head).to eq("")
  end

  it "shows the tagline, tidied, and keeps it short" do
    setting.update!(tagline: "  For the   Diva in You ")
    expect(setting.tagline).to eq("For the Diva in You")
    expect(view.parallex_site_header).to include("For the Diva in You")
    expect(setting.tap { |s| s.tagline = "x" * 121 }).not_to be_valid
  end

  it "shows the name as the mark when there is a tagline and no logo" do
    setting.update!(business_name: "Your Wig Shop", tagline: "For the Diva in You")
    html = view.parallex_site_header
    expect(html).to include("<strong>Your Wig Shop</strong>", 'href="/"')
  end

  it "shows the name next to the logo when the owner switches that on, and not otherwise" do
    logo = medium("logo.jpg", alt: "Mark")
    setting.update!(business_name: "Parallex Prints", logo_id: logo.id)
    allow(setting).to receive(:logo).and_return(logo)
    allow(pages::Setting).to receive(:first).and_return(setting)
    expect(view.parallex_site_header).not_to include("Parallex Prints</strong>")
    expect(view.parallex_site_header).to include('alt="Mark"')
    setting.update!(show_name_with_logo: true)
    html = view.parallex_site_header
    expect(html).to include('src="/files/logo.jpg"', '<strong class="site-name">Parallex Prints</strong>', 'href="/"')
    expect(html).to include('alt=""')
  end

  it "adds the switch with an upgrade that is safe to run twice, off by default" do
    expect(pages::Setting.new.show_name_with_logo).to be(false)
    expect { 2.times { AddNameBesideLogoToParallexCmsPages.new.up } }.not_to raise_error
    root = File.expand_path("../engines/parallex_cms-pages/lib/generators/parallex_cms/pages", __dir__)
    expect(File.read(File.join(root, "install_generator.rb"))).to include("add_name_beside_logo.rb.tt")
    expect(File.read(File.join(root, "upgrade_generator.rb"))).to include('"add_name_beside_logo"')
  end

  it "shows the logo linked home, with the words a screen reader says" do
    logo = medium("logo.jpg", alt: "Your Wig Shop")
    setting.update!(logo_id: logo.id, tagline: "For the Diva in You")
    allow(setting).to receive(:logo).and_return(logo)
    allow(pages::Setting).to receive(:first).and_return(setting)
    html = view.parallex_site_header
    expect(html).to include('src="/files/logo.jpg"', 'alt="Your Wig Shop"', "For the Diva in You")
  end

  it "puts the favicon and a sharing picture in the head, unless the page has its own" do
    logo = medium("logo.jpg")
    icon = medium("icon.png")
    setting.update!(logo_id: logo.id, favicon_id: icon.id)
    allow(setting).to receive(:logo).and_return(logo)
    allow(setting).to receive(:favicon).and_return(icon)
    allow(pages::Setting).to receive(:first).and_return(setting)
    html = view.parallex_site_head
    expect(html).to include('rel="icon" href="/files/icon.png"', 'rel="apple-touch-icon"', 'property="og:image" content="/files/logo.jpg"')
    view.image_given = true
    expect(view.parallex_site_head).not_to include("og:image")
  end

  it "gives the site name, the business name when there is one" do
    expect(view.parallex_site_name("Fallback")).to eq("Fallback")
    setting.update!(business_name: "Your Wig Shop")
    expect(view.parallex_site_name("Fallback")).to eq("Your Wig Shop")
  end

  it "has an upgrade that is safe to run twice, and is in the install and the upgrade" do
    root = File.expand_path("../engines/parallex_cms-pages/lib/generators/parallex_cms/pages", __dir__)
    expect { 2.times { AddIdentityToParallexCmsPages.new.up } }.not_to raise_error
    expect(File.read(File.join(root, "install_generator.rb"))).to include("add_identity.rb.tt", "parallex_site_head", "parallex_site_header")
    expect(File.read(File.join(root, "upgrade_generator.rb"))).to include('"add_identity"', "parallex_site_head")
  end
end

RSpec.describe "Rails' own addresses are not pages" do
  before { require "parallex_cms/pages/reserved_paths" }

  let(:page_address) { ParallexCms::Pages::ReservedPaths.page_address }

  it "keeps uploaded pictures out of the page catch-all" do
    expect(page_address.call(Struct.new(:path).new("/rails/active_storage/blobs/redirect/abc/logo.jpg"))).to be(false)
  end

  it "still lets every other address be a page" do
    %w[/about /about/team /shipping-and-returns /railsy].each do |path|
      expect(page_address.call(Struct.new(:path).new(path))).to be(true)
    end
  end
end
