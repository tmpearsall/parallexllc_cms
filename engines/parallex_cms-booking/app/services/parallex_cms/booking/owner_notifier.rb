# frozen_string_literal: true

module ParallexCms
  module Booking
    # Emails the shop owner when a visit request arrives. Called after the request is saved, and it never
    # raises: a broken mail server must not lose a request. A failure goes to the log and nothing else.
    module OwnerNotifier
      # Returns true when an email was handed to the mail server, false otherwise.
      def self.notify(visit_request)
        to = owner_email
        return false if to.blank?

        OwnerMailer.new_visit_request(visit_request, to).deliver_now
        true
      rescue StandardError => e
        Rails.logger&.error("[parallex_cms booking] owner email failed: #{e.class}: #{e.message}")
        false
      end

      # What the owner saved in the shop settings when the shop has them, otherwise the environment.
      def self.owner_email
        saved = defined?(ParallexCms::Commerce::ShopSetting) ? ParallexCms::Commerce::ShopSetting.owner_email : nil
        saved.presence || ENV["SHOP_OWNER_EMAIL"].presence
      rescue StandardError
        ENV["SHOP_OWNER_EMAIL"].presence
      end

      def self.shop_phone
        saved = defined?(ParallexCms::Commerce::ShopSetting) && ParallexCms::Commerce::ShopSetting.table_exists? ? ParallexCms::Commerce::ShopSetting.order(:id).first&.shop_phone : nil
        saved.presence || ENV["SHOP_PHONE"].presence
      rescue StandardError
        ENV["SHOP_PHONE"].presence
      end

      def self.shop_name
        saved = defined?(ParallexCms::Commerce::ShopSetting) ? ParallexCms::Commerce::ShopSetting.shop_name : nil
        saved.presence || ENV["SHOP_NAME"].presence
      rescue StandardError
        ENV["SHOP_NAME"].presence
      end
    end
  end
end
