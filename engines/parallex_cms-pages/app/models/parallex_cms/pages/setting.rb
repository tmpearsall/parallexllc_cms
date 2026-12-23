# frozen_string_literal: true

require "securerandom"

module ParallexCms
  module Pages
    # The one row of site-wide switches. Coming soon hides the site from the public; the owner and
    # anyone with the preview link still see it.
    class Setting < ApplicationRecord
      self.table_name_prefix = "parallex_cms_pages_"
      self.table_name = "parallex_cms_pages_settings"

      # --- Identity: the logo and favicon are pictures from the library; the tagline is one short line ---

      belongs_to :logo, class_name: "ParallexCms::Pages::Medium", optional: true
      belongs_to :favicon, class_name: "ParallexCms::Pages::Medium", optional: true
      validates :tagline, length: { maximum: 120 }, if: -> { has_attribute?(:tagline) }
      before_validation { self.tagline = tagline.to_s.squish.presence if has_attribute?(:tagline) }

      before_create { self.preview_token = SecureRandom.hex(16) if preview_token.blank? }

      def self.current
        first || create!(headline: "Coming soon", message: "We are getting ready. Please check back soon.")
      end

      # --- Business details: shown on every page and given to search engines as local-business data ---

      BUSINESS_TYPES = { "LocalBusiness" => "Local business", "Store" => "Shop or store",
                         "HealthAndBeautyBusiness" => "Health and beauty business",
                         "ProfessionalService" => "Professional service" }.freeze

      # [key, name for people, name search engines use]
      DAYS = [%w[mon Monday Monday], %w[tue Tuesday Tuesday], %w[wed Wednesday Wednesday], %w[thu Thursday Thursday],
              %w[fri Friday Friday], %w[sat Saturday Saturday], %w[sun Sunday Sunday]].freeze
      TIME_FORMAT = /\A([01]\d|2[0-3]):[0-5]\d\z/

      before_validation :tidy_business_text
      validates :business_type, inclusion: { in: BUSINESS_TYPES.keys }, allow_nil: true, if: -> { has_attribute?(:business_type) }
      validates :business_name, :city, :region, length: { maximum: 120 }, if: -> { has_attribute?(:business_name) }
      validates :phone, length: { maximum: 40 }, if: -> { has_attribute?(:business_name) }
      validate :hours_make_sense, if: -> { has_attribute?(:hours) }

      DAYS.each do |key, _label, _schema|
        %w[opens closes].each do |part|
          define_method(:"hours_#{key}_#{part}") { (hours || {}).dig(key, part) }
          define_method(:"hours_#{key}_#{part}=") do |value|
            current = (hours || {}).deep_dup
            day = current[key] || {}
            value = value.to_s.strip
            value.empty? ? day.delete(part) : day[part] = value
            day.empty? ? current.delete(key) : current[key] = day
            self.hours = current
          end
        end
      end

      def display_name
        business_name.presence || commerce_value(:shop_name)
      end

      def display_phone
        phone.presence || commerce_value(:shop_phone)
      end

      # What a phone dials: digits and a leading plus.
      def phone_link
        display_phone && "tel:#{display_phone.gsub(/[^0-9+]/, '')}"
      end

      def address_lines
        [street.presence, [city.presence, [region.presence, postal_code.presence].compact.join(" ").presence].compact.join(", ").presence].compact
      end

      # Worth showing on the site: a name, and a way to reach or find the business.
      def business_details?
        display_name.present? && (display_phone.present? || address_lines.any?)
      end

      # [["Monday", "10 AM to 6 PM"], ["Sunday", "Closed"], ...]
      def hours_lines
        DAYS.map do |key, label, _|
          day = (hours || {})[key]
          [label, day ? "#{plain_time(day['opens'])} to #{plain_time(day['closes'])}" : "Closed"]
        end
      end

      def any_hours? = (hours || {}).any?

      # The business as search engines read it. `url` is the site's address.
      def local_business_json_ld(url:)
        data = { "@context" => "https://schema.org", "@type" => business_type.presence || "LocalBusiness",
                 "name" => display_name, "url" => url }
        data["telephone"] = display_phone if display_phone.present?
        if address_lines.any?
          data["address"] = { "@type" => "PostalAddress", "streetAddress" => street, "addressLocality" => city,
                              "addressRegion" => region, "postalCode" => postal_code, "addressCountry" => "US" }.compact_blank
        end
        specs = DAYS.filter_map do |key, _label, schema|
          day = (hours || {})[key]
          { "@type" => "OpeningHoursSpecification", "dayOfWeek" => schema, "opens" => day["opens"], "closes" => day["closes"] } if day
        end
        data["openingHoursSpecification"] = specs if specs.any?
        data["areaServed"] = area_served if area_served.present?
        data
      end

      def local_business_json_ld_text(url:)
        local_business_json_ld(url: url).to_json.gsub("<", "\\u003c")
      end

      def new_preview_token!
        update!(preview_token: SecureRandom.hex(16))
      end

      private

      def tidy_business_text
        %i[business_name business_type phone street city region postal_code hours_note area_served].each do |column|
          self[column] = self[column].to_s.squish.presence if has_attribute?(column)
        end
      end

      def hours_make_sense
        (hours || {}).each do |key, day|
          label = DAYS.find { |k, _, _| k == key }&.at(1)
          next errors.add(:hours, "has a day this site does not know") unless label

          opens, closes = day.values_at("opens", "closes")
          if opens.blank? || closes.blank?
            errors.add(:hours, "for #{label} needs both an opening and a closing time, or leave both empty if you are closed")
          elsif opens !~ TIME_FORMAT || closes !~ TIME_FORMAT
            errors.add(:hours, "for #{label} has a time this site cannot read")
          elsif closes <= opens
            errors.add(:hours, "for #{label}: closing time must be after the opening time")
          end
        end
      end

      def plain_time(value)
        hour, minute = value.to_s.split(":").map(&:to_i)
        suffix = hour >= 12 ? "PM" : "AM"
        shown = hour % 12
        shown = 12 if shown.zero?
        minute.to_i.zero? ? "#{shown} #{suffix}" : format("%d:%02d %s", shown, minute, suffix)
      end

      # The shop's name and phone from the shop settings when this site has a shop, so they are typed once.
      def commerce_value(attribute)
        return nil unless defined?(ParallexCms::Commerce::ShopSetting) && ParallexCms::Commerce::ShopSetting.table_exists?

        row = ParallexCms::Commerce::ShopSetting.order(:id).first
        row&.public_send(attribute).presence
      rescue StandardError
        nil
      end
    end
  end
end
