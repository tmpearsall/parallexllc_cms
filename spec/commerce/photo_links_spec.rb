# frozen_string_literal: true

require "support/commerce_db"
require "stringio"
services = File.expand_path("../../engines/parallex_cms-commerce/app/services/parallex_cms/commerce", __dir__)
require File.join(services, "photo_fetcher")
require File.join(services, "catalog_import")

RSpec.describe "Photo links in a catalog sheet" do
  let(:commerce) { ParallexCms::Commerce }
  let(:fetcher_class) { commerce::PhotoFetcher }
  let(:photo) { fetcher_class::Photo.new(StringIO.new("x"), "tina.webp", "image/webp") }
  let(:attached) { [] }

  def sheet(links)
    "sku,product_name,price,photo_urls\nW1,Tina,99.00,#{links.inspect}\n"
  end

  before do
    list = attached
    photos = Object.new
    photos.define_singleton_method(:attach) { |**args| list << args }
    allow_any_instance_of(commerce::Product).to receive(:photos).and_return(photos)
  end

  it "attaches each picture when the product is first made" do
    fetcher = class_double(fetcher_class, fetch: photo)
    importer = commerce::CatalogImport.new(sheet("https://a.test/1.webp https://a.test/2.webp"), photo_fetcher: fetcher)
    importer.apply!
    expect(attached.size).to eq(2)
    expect(attached.first).to include(filename: "tina.webp", content_type: "image/webp")
    expect(importer.photo_problems).to be_empty
  end

  it "separates links with a bar too" do
    fetcher = class_double(fetcher_class, fetch: photo)
    commerce::CatalogImport.new(sheet("https://a.test/1.webp|https://a.test/2.webp"), photo_fetcher: fetcher).apply!
    expect(attached.size).to eq(2)
  end

  it "keeps the product and says which picture did not load" do
    fetcher = class_double(fetcher_class)
    allow(fetcher).to receive(:fetch).and_raise(fetcher_class::Error, "the server answered 404")
    importer = commerce::CatalogImport.new(sheet("https://a.test/gone.webp"), photo_fetcher: fetcher)
    counts = importer.apply!
    expect(counts[:create]).to eq(1)
    expect(commerce::Product.where(name: "Tina").count).to eq(1)
    expect(importer.photo_problems).to eq([["Tina", "https://a.test/gone.webp", "the server answered 404"]])
  end

  it "checks the links before anything is saved" do
    result = commerce::CatalogImport.new(sheet("http://a.test/1.jpg")).preview
    expect(result.rows.first.message).to match(/https:\/\/ links/)
    result = commerce::CatalogImport.new(sheet((1..7).map { |i| "https://a.test/#{i}.jpg" }.join(" "))).preview
    expect(result.rows.first.message).to match(/at most 6/)
  end

  it "does not touch the photos of a product that already exists" do
    commerce::Product.create!(name: "Tina", price_dollars: "99")
    fetcher = class_double(fetcher_class)
    expect(fetcher).not_to receive(:fetch)
    commerce::CatalogImport.new(sheet("https://a.test/1.webp"), photo_fetcher: fetcher).apply!
    expect(attached).to be_empty
  end

  describe "the fetcher's rules" do
    let(:fetcher) { fetcher_class.new }

    it "refuses plain http, other schemes and junk" do
      ["http://a.test/x.jpg", "ftp://a.test/x.jpg", "file:///etc/passwd", "not a url"].each do |url|
        expect { fetcher.checked_uri(url) }.to raise_error(fetcher_class::Error)
      end
    end

    it "refuses private and local addresses" do
      allow(Resolv).to receive(:getaddresses).and_return(["127.0.0.1"])
      expect { fetcher.checked_uri("https://evil.test/x.jpg") }.to raise_error(fetcher_class::Error, /private/)
      %w[10.0.0.5 192.168.1.9 169.254.169.254 ::1].each do |ip|
        allow(Resolv).to receive(:getaddresses).and_return([ip])
        expect { fetcher.checked_uri("https://evil.test/x.jpg") }.to raise_error(fetcher_class::Error, /private/)
      end
    end

    it "accepts a public https address" do
      allow(Resolv).to receive(:getaddresses).and_return(["93.184.216.34"])
      expect(fetcher.checked_uri("https://cdn.test/x.jpg").host).to eq("cdn.test")
    end

    it "takes only picture types" do
      response = double(:[] => "text/html", body: "<html>")
      expect { fetcher.send(:photo_from, response, URI("https://cdn.test/x")) }.to raise_error(fetcher_class::Error, /picture/)
    end
  end
end
