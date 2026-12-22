# frozen_string_literal: true

require "support/commerce_db"

RSpec.describe ParallexCms::Commerce::ProductSeo do
  let(:commerce) { ParallexCms::Commerce }
  let(:product) do
    commerce::Product.create!(name: "Tina", brand: "Ms. Diva's Hair", price_dollars: "99.00",
                              description: "<p>Soft <b>short</b> wig.</p>")
  end
  let(:seo) { product.seo(site_name: "Your Wig Shop") }

  it "builds a title from the name, brand and shop when nothing is typed" do
    expect(seo.title).to eq("Tina by Ms. Diva's Hair | Your Wig Shop")
  end

  it "leaves the brand out when the name already holds it" do
    product.update!(name: "Ms. Diva's Hair Tina")
    expect(product.seo.title).to eq("Ms. Diva's Hair Tina")
  end

  it "uses what the owner typed over the defaults" do
    product.update!(meta_title: "  Short   gray wig in Leesburg ", meta_description: "Try it on in the shop.", photo_alt: "Gray wig, front view")
    expect(seo.title).to eq("Short gray wig in Leesburg")
    expect(seo.description).to eq("Try it on in the shop.")
    expect(seo.photo_alt(0)).to eq("Gray wig, front view")
    expect(seo.photo_alt(1)).to eq("Gray wig, front view, photo 2")
  end

  it "makes the description from the product text, without tags" do
    expect(seo.description).to eq("Soft short wig.")
  end

  it "falls back to a plain sentence with the price" do
    product.update!(description: nil)
    expect(seo.description).to eq("Tina by Ms. Diva's Hair, $99.00. From Your Wig Shop.")
  end

  it "cuts a long description at a word" do
    product.update!(description: "word " * 80)
    expect(seo.description.length).to be <= 155
    expect(seo.description).to end_with("...")
  end

  it "refuses over-long search text" do
    product.meta_title = "x" * 121
    expect(product).not_to be_valid
  end

  describe "#json_ld" do
    it "gives one price when every option costs the same" do
      product.variants.create!(sku: "T-1", stock_quantity: 2)
      data = seo.json_ld(url: "https://shop.test/shop/products/1", image_urls: ["https://shop.test/a.jpg"])
      expect(data["@type"]).to eq("Product")
      expect(data["sku"]).to eq("T-1")
      expect(data["image"]).to eq(["https://shop.test/a.jpg"])
      expect(data["brand"]).to eq("@type" => "Brand", "name" => "Ms. Diva's Hair")
      expect(data["offers"]).to include("@type" => "Offer", "price" => "99.00", "priceCurrency" => "USD",
                                        "availability" => "https://schema.org/InStock")
      expect(data).not_to have_key("aggregateRating")
    end

    it "gives a price range when options differ, and says out of stock when none is left" do
      product.variants.create!(sku: "T-1", stock_quantity: 0)
      product.variants.create!(sku: "T-2", stock_quantity: 0, price_dollars: "120.00")
      data = seo.json_ld(url: "https://shop.test/p")
      expect(data["offers"]).to include("@type" => "AggregateOffer", "lowPrice" => "99.00", "highPrice" => "120.00",
                                        "offerCount" => 2, "availability" => "https://schema.org/OutOfStock")
      expect(data).not_to have_key("sku")
    end

    it "adds the rating only when there are reviews" do
      data = seo.json_ld(url: "https://shop.test/p", rating: 4.5, review_count: 2)
      expect(data["aggregateRating"]).to include("ratingValue" => 4.5, "reviewCount" => 2)
    end

    it "cannot be used to close the script tag" do
      product.update!(name: "</script><b>x")
      expect(product.seo.json_ld_text(url: "https://shop.test/p")).not_to include("</script>")
    end
  end
end
