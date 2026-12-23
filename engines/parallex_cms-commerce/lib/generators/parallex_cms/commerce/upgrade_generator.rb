# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Commerce
    module Generators
      # `bin/rails generate parallex_cms:commerce:upgrade` -- for a shop that was installed with an
      # older version of this engine. It copies the migrations for columns added since, then you run
      # `bin/rails db:migrate`. A new install does not need it: the install generator already has them.
      class UpgradeGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          {
            "add_shipping_address_to_orders" => "add_shipping_address_to_parallex_cms_commerce_orders",
            "add_fulfillment_to_orders" => "add_fulfillment_to_parallex_cms_commerce_orders",
            "add_quote_requests" => "add_quote_requests_to_parallex_cms_commerce",
            "add_shop_settings" => "add_shop_settings_to_parallex_cms_commerce",
            "add_made_to_order_and_try_on_to_products" => "add_made_to_order_and_try_on_to_parallex_cms_commerce_products",
            "add_contact_to_carts" => "add_contact_to_parallex_cms_commerce_carts",
            "add_supplier_ordering_and_payment_hold" => "add_supplier_ordering_and_payment_hold_to_parallex_cms_commerce",
            "add_category_to_products" => "add_category_to_parallex_cms_commerce_products",
            "add_phone_orders_and_receipts" => "add_phone_orders_and_receipts_to_parallex_cms_commerce",
            "add_options_to_variants" => "add_options_to_parallex_cms_commerce_variants",
            "add_lead_time_to_products" => "add_lead_time_to_parallex_cms_commerce_products",
            "add_personalization_choices" => "add_personalization_choices_to_parallex_cms_commerce",
            "add_store_features" => "add_store_features_to_parallex_cms_commerce",
            "add_api_keys" => "add_api_keys_to_parallex_cms_commerce",
            "add_seo_to_products" => "add_seo_to_parallex_cms_commerce_products",
            "add_color_palette" => "add_color_palette_to_parallex_cms_commerce",
            "add_materials_and_quote_contact" => "add_materials_and_quote_contact_to_parallex_cms_commerce",
            "add_choice_and_quote_settings" => "add_choice_and_quote_settings_to_parallex_cms_commerce",
            "add_paypal" => "add_paypal_to_parallex_cms_commerce",
            "add_return_rules" => "add_return_rules_to_parallex_cms_commerce",
            "add_shop_wording" => "add_shop_wording_to_parallex_cms_commerce",
            "add_material_joins" => "add_material_joins_to_parallex_cms_commerce",
            "add_shipping_choice" => "add_shipping_choice_to_parallex_cms_commerce"
          }.each do |template, file|
            migration_template "#{template}.rb.tt", "db/migrate/#{file}.rb"
          end
        end

        def print_post_upgrade
          say "\nNow run: bin/rails db:migrate", :green
        end
      end
    end
  end
end
