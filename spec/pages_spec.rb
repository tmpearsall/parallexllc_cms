# frozen_string_literal: true

require "support/pages_db"
require "rack/mock"

RSpec.describe "Pages engine" do
  let(:pages) { OsparnaCms::Pages }

  describe OsparnaCms::Pages::Page do
    it "builds the address from the title" do
      expect(pages::Page.create!(title: "About Us").slug).to eq("about-us")
    end

    it "refuses addresses another part of the site uses" do
      %w[shop admin manage blog].each do |slug|
        expect(pages::Page.new(title: "X", slug: slug)).not_to be_valid
      end
    end

    it "keeps only one home page" do
      first = pages::Page.create!(title: "Home", home: true, status: "published")
      pages::Page.create!(title: "Start", home: true, status: "published")
      expect(first.reload.home).to be(false)
      expect(pages::Page.home_page.title).to eq("Start")
    end

    it "shows only published pages, and menu pages in order" do
      pages::Page.create!(title: "Second", show_in_menu: true, position: 2, status: "published")
      pages::Page.create!(title: "First", show_in_menu: true, position: 1, status: "published", menu_label: "Begin")
      pages::Page.create!(title: "Hidden", show_in_menu: true, position: 0)
      expect(pages::Page.in_menu.map(&:menu_title)).to eq(%w[Begin Second])
      expect(pages::Page.home_page).to be_nil
    end
  end

  describe "sub-pages" do
    let!(:about) { pages::Page.create!(title: "About", status: "published", show_in_menu: true, position: 1) }

    def sub(title, **over)
      pages::Page.create!({ title: title, parent: about, status: "published" }.merge(over))
    end

    it "gives a sub-page the address parent/child" do
      team = sub("Team")
      expect(team.path).to eq("about/team")
      expect(team.url_path).to eq("/about/team")
    end

    it "lets two parents each have a sub-page with the same address" do
      other = pages::Page.create!(title: "Help", status: "published")
      sub("Contact")
      expect(pages::Page.new(title: "Contact", parent: other)).to be_valid
      expect(pages::Page.new(title: "Contact", parent: about)).not_to be_valid
    end

    it "lets a sub-page use a word a top-level page cannot, but not a top-level word twice" do
      expect(pages::Page.new(title: "Shop", slug: "shop", parent: about)).to be_valid
      expect(pages::Page.new(title: "About", slug: "about")).not_to be_valid
    end

    it "goes two levels deep and no more" do
      team = sub("Team")
      deeper = pages::Page.new(title: "Founders", parent: team)
      expect(deeper).not_to be_valid
      expect(deeper.errors.full_messages.join).to include("two levels")
    end

    it "does not let a page with sub-pages, the home page, or a page itself go under another page" do
      sub("Team")
      other = pages::Page.create!(title: "Help")
      expect(about.tap { |p| p.parent = other }).not_to be_valid
      home = pages::Page.create!(title: "Home", home: true)
      expect(home.tap { |p| p.parent = about }).not_to be_valid
      expect(other.tap { |p| p.parent_id = other.id }).not_to be_valid
    end

    it "finds a sub-page only while it and its parent are published" do
      team = sub("Team")
      expect(pages::Page.find_public("about/team")).to eq(team)
      about.unpublish!
      expect(pages::Page.find_public("about/team")).to be_nil
      about.publish!
      team.unpublish!
      expect(pages::Page.find_public("about/team")).to be_nil
      expect(pages::Page.find_public("about")).to eq(about)
    end

    it "refuses a path of three parts, or a sub-page under the wrong parent" do
      sub("Team")
      pages::Page.create!(title: "Help", status: "published")
      expect(pages::Page.find_public("about/team/more")).to be_nil
      expect(pages::Page.find_public("help/team")).to be_nil
    end

    it "keeps the sub-pages from being orphaned by deleting the parent" do
      sub("Team")
      expect(about.destroy).to be(false)
      expect(pages::Page.exists?(about.id)).to be(true)
    end

    it "lists the tree with each sub-page under its parent" do
      help = pages::Page.create!(title: "Help", position: 2)
      sub("Team", position: 1)
      expect(pages::Page.tree.map { |page, depth| [page.title, depth] }).to eq([["About", 0], ["Team", 1], ["Help", 0]])
      expect(help.children).to be_empty
    end

    it "shows menu sub-pages under their parent, and only published ones" do
      sub("Team", show_in_menu: true)
      sub("Jobs", show_in_menu: true, status: "draft")
      sub("History")
      expect(pages::Page.in_menu.map(&:title)).to eq(["About"])
      expect(about.menu_children.map(&:title)).to eq(["Team"])
    end
  end

  describe OsparnaCms::Pages::ComingSoon do
    let(:inner) { ->(_env) { [200, { "content-type" => "text/plain" }, ["real site"]] } }
    let(:app) { described_class.new(inner) }
    let(:request) { Rack::MockRequest.new(app) }

    it "lets everyone in while coming soon is off" do
      pages::Setting.current
      expect(request.get("/").body).to eq("real site")
    end

    context "when it is on" do
      let!(:setting) { pages::Setting.current.tap { |s| s.update!(coming_soon: true, headline: "Opening <soon>", message: "Back in May.\n\nThank you.") } }

      it "shows the announcement with a temporary status, and escapes the owner's words" do
        response = request.get("/shop")
        expect(response.status).to eq(503)
        expect(response.headers["retry-after"]).to eq("3600")
        expect(response.body).to include("Opening &lt;soon&gt;", "<p>Back in May.</p>", "<p>Thank you.</p>")
        expect(response.body).not_to include("real site")
      end

      it "keeps the owner's screens, health check and Stripe webhook open" do
        %w[/admin/session /manage/pages /up /shop/webhooks /assets/app.css].each do |path|
          expect(request.get(path).body).to eq("real site"), path
        end
      end

      it "opens the real site for the private link, then remembers with a cookie" do
        redirect = request.get("/?preview=#{setting.preview_token}")
        expect(redirect.status).to eq(302)
        cookie = redirect.headers["set-cookie"].to_s[/osparna_preview=[0-9a-f]+/]
        expect(cookie).to be_present
        expect(request.get("/", "HTTP_COOKIE" => cookie).body).to eq("real site")
      end

      it "refuses a wrong private link" do
        expect(request.get("/?preview=wrong").status).to eq(503)
        expect(request.get("/", "HTTP_COOKIE" => "osparna_preview=wrong").status).to eq(503)
      end

      it "stops an old private link working after a new one is made" do
        old = setting.preview_token
        setting.new_preview_token!
        expect(request.get("/?preview=#{old}").status).to eq(503)
      end
    end
  end
end
