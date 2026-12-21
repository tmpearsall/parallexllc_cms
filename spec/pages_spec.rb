# frozen_string_literal: true

require "support/pages_db"
require "rack/mock"

RSpec.describe "Pages engine" do
  let(:pages) { ParallexCms::Pages }

  describe ParallexCms::Pages::Page do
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

  describe "redirects" do
    let(:redirect) { pages::Redirect }

    it "keeps an old address pointing at the new one when a published page's address changes" do
      page = pages::Page.create!(title: "About", status: "published")
      page.update!(slug: "about-us")
      expect(redirect.target_for("/about")).to eq("/about-us")
      page.update!(slug: "company")
      expect(redirect.target_for("/about")).to eq("/company")
      expect(redirect.target_for("/about-us")).to eq("/company")
    end

    it "leaves nothing behind for a draft, and turns the redirect around when a page moves back" do
      draft = pages::Page.create!(title: "Soon")
      draft.update!(slug: "later")
      expect(redirect.count).to eq(0)
      page = pages::Page.create!(title: "About", status: "published")
      page.update!(slug: "about-us")
      page.update!(slug: "about")
      expect(redirect.target_for("/about")).to be_nil
      expect(redirect.target_for("/about-us")).to eq("/about")
      expect(redirect.count).to eq(1)
    end

    it "redirects published sub-pages when their parent's address changes, and when one moves" do
      about = pages::Page.create!(title: "About", status: "published")
      team = pages::Page.create!(title: "Team", parent: about, status: "published")
      about.update!(slug: "company")
      expect(redirect.target_for("/about/team")).to eq("/company/team")
      other = pages::Page.create!(title: "Help", status: "published")
      team.update!(parent: other)
      expect(redirect.target_for("/company/team")).to eq("/help/team")
      expect(redirect.target_for("/about/team")).to eq("/help/team")
    end

    it "checks what the owner types" do
      expect(redirect.new(from_path: "old", to_path: "/new")).to be_valid
      expect(redirect.new(from_path: "/a b", to_path: "/new")).not_to be_valid
      expect(redirect.new(from_path: "/same", to_path: "/same/")).not_to be_valid
      expect(redirect.new(from_path: "/", to_path: "/new")).not_to be_valid
      expect(redirect.new(from_path: "/x", to_path: "javascript:alert(1)")).not_to be_valid
      expect(redirect.new(from_path: "/x", to_path: "https://example.com/y")).to be_valid
    end

    describe "the middleware" do
      let(:inner) { ->(_env) { [200, { "content-type" => "text/plain" }, ["real site"]] } }
      let(:request) { Rack::MockRequest.new(ParallexCms::Pages::Redirector.new(inner)) }

      before { redirect.create!(from_path: "/old", to_path: "/new") }

      it "sends a permanent redirect and keeps the query" do
        response = request.get("/old?utm=1")
        expect(response.status).to eq(301)
        expect(response.headers["location"]).to eq("/new?utm=1")
      end

      it "only redirects reads, never the owner's screens, and lets a live page win" do
        expect(request.post("/old").body).to eq("real site")
        redirect.create!(from_path: "/manage/pages", to_path: "/elsewhere")
        expect(request.get("/manage/pages").body).to eq("real site")
        pages::Page.create!(title: "Old", slug: "old", status: "published")
        expect(request.get("/old").body).to eq("real site")
        expect(request.get("/nothing").body).to eq("real site")
      end
    end
  end

  describe "search and layout fields" do
    it "uses the page title and the start of the text when the owner leaves the search fields empty" do
      page = pages::Page.create!(title: "About", body: "<p>We make <b>wigs</b> for people who need them.</p>")
      expect(page.seo_title).to eq("About")
      expect(page.seo_description).to eq("We make wigs for people who need them.")
      page.update!(meta_title: "About our shop", meta_description: "Our story.")
      expect(page.seo_title).to eq("About our shop")
      expect(page.seo_description).to eq("Our story.")
    end

    it "offers three widths and refuses others" do
      expect(pages::Page.new(title: "x", layout: "wide").max_width).to eq("72rem")
      expect(pages::Page.new(title: "x", layout: "huge")).not_to be_valid
      expect(pages::Page.new(title: "x").show_title).to be(true)
    end
  end

  describe "the sitemap" do
    it "lists the home page, published pages and sub-pages, not drafts or sub-pages of drafts" do
      pages::Page.create!(title: "Home", home: true, status: "published")
      about = pages::Page.create!(title: "About", status: "published")
      pages::Page.create!(title: "Team", parent: about, status: "published")
      draft = pages::Page.create!(title: "Soon")
      pages::Page.create!(title: "Plans", parent: draft, status: "published")
      paths = ParallexCms::Pages::Sitemap.entries.map(&:first)
      expect(paths).to eq(["/", "/about", "/about/team"])
      xml = ParallexCms::Pages::Sitemap.xml("https://shop.test/")
      expect(xml).to include("<loc>https://shop.test/about/team</loc>")
    end

    it "takes addresses from other features, and survives one that fails" do
      source = ->() { [["/blog", nil]] }
      broken = -> { raise "boom" }
      ParallexCms::Pages::Sitemap.sources.push(source, broken)
      expect(ParallexCms::Pages::Sitemap.entries.map(&:first)).to include("/blog")
    ensure
      ParallexCms::Pages::Sitemap.sources.delete(source)
      ParallexCms::Pages::Sitemap.sources.delete(broken)
    end
  end

  describe ParallexCms::Pages::ComingSoon do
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
        cookie = redirect.headers["set-cookie"].to_s[/parallex_preview=[0-9a-f]+/]
        expect(cookie).to be_present
        expect(request.get("/", "HTTP_COOKIE" => cookie).body).to eq("real site")
      end

      it "refuses a wrong private link" do
        expect(request.get("/?preview=wrong").status).to eq(503)
        expect(request.get("/", "HTTP_COOKIE" => "parallex_preview=wrong").status).to eq(503)
      end

      it "stops an old private link working after a new one is made" do
        old = setting.preview_token
        setting.new_preview_token!
        expect(request.get("/?preview=#{old}").status).to eq(503)
      end
    end
  end
end
