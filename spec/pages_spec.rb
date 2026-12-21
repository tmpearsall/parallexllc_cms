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
