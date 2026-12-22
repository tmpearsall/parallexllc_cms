# frozen_string_literal: true

require "json"

module ParallexCms
  module Commerce
    # What search engines and social sites read from a product page: the title and description shown in
    # results, the words that describe each photo, and the structured data (price, availability, rating)
    # that lets a result show them. Whatever the owner typed wins; blank fields fall back to the product's
    # own name, brand, description and price, so a product with nothing filled in still reads well.
    class ProductSeo
      CURRENCY = "USD"
      DESCRIPTION_LENGTH = 155

      def initialize(product, site_name: nil)
        @product = product
        @site_name = site_name.to_s.squish.presence
      end

      # "Tina by Ms. Diva's Hair | Your Wig Shop". The brand is left out when the name already holds it.
      def title
        own = text(:meta_title)
        return own if own

        [display_name, @site_name].compact.join(" | ")
      end

      def description
        own = text(:meta_description)
        return own if own

        body = ActionView::Base.full_sanitizer.sanitize(@product.description.to_s).to_s.squish
        return body.truncate(DESCRIPTION_LENGTH, separator: " ") if body.present?

        sentence = "#{display_name}, #{price_text}."
        @site_name ? "#{sentence} From #{@site_name}." : sentence
      end

      # The words that describe photo number `index` (0 is the first). Later photos are numbered.
      def photo_alt(index = 0)
        base = text(:photo_alt) || display_name
        index.zero? ? base : "#{base}, photo #{index + 1}"
      end

      # Structured data for the page. image_urls are full addresses; rating and review_count come from
      # approved reviews and are left out when there are none.
      def json_ld(url:, image_urls: [], rating: nil, review_count: 0)
        data = { "@context" => "https://schema.org", "@type" => "Product",
                 "name" => @product.name, "description" => description, "url" => url }
        data["image"] = image_urls if image_urls.any?
        data["brand"] = { "@type" => "Brand", "name" => @product.brand } if @product.brand.to_s.strip != ""
        skus = variants.map(&:sku).map(&:to_s).reject(&:empty?)
        data["sku"] = skus.first if skus.one?
        data["offers"] = offers(url)
        if rating && review_count.to_i.positive?
          data["aggregateRating"] = { "@type" => "AggregateRating", "ratingValue" => rating, "reviewCount" => review_count }
        end
        data
      end

      # The same data as text for a <script type="application/ld+json"> tag. "<" is escaped so a product
      # name can never close the tag early.
      def json_ld_text(**args)
        json_ld(**args).to_json.gsub("<", "\\u003c")
      end

      private

      def variants
        @variants ||= @product.variants.to_a
      end

      def text(column)
        return nil unless @product.has_attribute?(column)

        @product[column].to_s.squish.presence
      end

      def display_name
        brand = @product.brand.to_s.squish
        name = @product.name.to_s.squish
        brand.empty? || name.downcase.include?(brand.downcase) ? name : "#{name} by #{brand}"
      end

      def cents(value) = format("%.2f", value / 100.0)

      def prices
        list = variants.map(&:effective_price_cents)
        list.empty? ? [@product.base_price_cents] : list
      end

      def price_text
        low, high = prices.minmax
        low == high ? "$#{cents(low)}" : "from $#{cents(low)}"
      end

      def availability
        in_stock = variants.empty? || variants.any? { |v| v.in_stock? }
        "https://schema.org/#{in_stock ? 'InStock' : 'OutOfStock'}"
      end

      def offers(url)
        low, high = prices.minmax
        if low == high
          { "@type" => "Offer", "url" => url, "priceCurrency" => CURRENCY, "price" => cents(low), "availability" => availability }
        else
          { "@type" => "AggregateOffer", "url" => url, "priceCurrency" => CURRENCY, "lowPrice" => cents(low),
            "highPrice" => cents(high), "offerCount" => prices.size, "availability" => availability }
        end
      end
    end
  end
end
