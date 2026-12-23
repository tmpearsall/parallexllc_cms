# frozen_string_literal: true

require "support/pages_db"
require "action_view"

RSpec.describe "Menu links" do
  let(:page_class) { ParallexCms::Pages::Page }

  def make(**attrs)
    page_class.create!({ title: "Shop", status: "published", show_in_menu: true }.merge(attrs))
  end

  it "accepts a path on this site or an https address" do
    expect(make(title: "A", link_url: "/shop")).to be_link
    expect(make(title: "B", link_url: "https://example.com/x").menu_href).to eq("https://example.com/x")
  end

  it "lets a link be titled like a reserved part of the site" do
    expect(make(title: "Shop", link_url: "/shop").slug).to eq("shop")
    expect(page_class.new(title: "Shop", status: "published")).not_to be_valid
  end

  it "rejects other addresses" do
    ["http://example.com", "//evil.test", "javascript:alert(1)", "shop"].each do |bad|
      page = page_class.new(title: "Bad", status: "published", link_url: bad)
      expect(page).not_to be_valid, bad
    end
  end

  it "sends the menu to the page address when there is no link" do
    page = make(title: "Plain")
    expect(page).not_to be_link
    expect(page.menu_href).to eq(page.url_path)
  end

  it "leaves links out of the sitemap" do
    make(title: "Visit", link_url: "/booking")
    plain = make(title: "About")
    require "parallex_cms/pages/sitemap"
    paths = ParallexCms::Pages::Sitemap.send(:page_entries).map(&:first)
    expect(paths).to include(plain.url_path)
    expect(paths).not_to include("/visit")
  end

  it "registers the migration with install and upgrade" do
    dir = File.expand_path("../engines/parallex_cms-pages/lib/generators/parallex_cms/pages", __dir__)
    expect(File.read("#{dir}/install_generator.rb")).to include("add_menu_links.rb.tt")
    expect(File.read("#{dir}/upgrade_generator.rb")).to include('"add_menu_links"')
  end
end
