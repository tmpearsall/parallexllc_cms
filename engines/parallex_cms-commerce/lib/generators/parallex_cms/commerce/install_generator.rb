# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record"

module ParallexCms
  module Commerce
    module Generators
      # `bin/rails generate parallex_cms:commerce:install` -- run automatically by
      # ParallexCms::AppGenerator when a new app is generated with --with commerce, but
      # also runnable directly against any existing Rails app.
      class InstallGenerator < Rails::Generators::Base
        include Rails::Generators::Migration

        source_root File.expand_path("templates", __dir__)

        def self.next_migration_number(dirname)
          ActiveRecord::Generators::Base.next_migration_number(dirname)
        end

        def copy_migrations
          %w[products variants carts cart_items orders order_items quote_requests shop_settings].each do |table|
            migration_template "create_#{table}.rb.tt", "db/migrate/create_parallex_cms_commerce_#{table}.rb"
          end
          # Shipping, tax, coupons, refunds, reviews, categories: one migration that adds them to the tables above.
          migration_template "add_store_features.rb.tt", "db/migrate/add_store_features_to_parallex_cms_commerce.rb"
          migration_template "add_api_keys.rb.tt", "db/migrate/add_api_keys_to_parallex_cms_commerce.rb"
          migration_template "add_seo_to_products.rb.tt", "db/migrate/add_seo_to_parallex_cms_commerce_products.rb"
          migration_template "add_color_palette.rb.tt", "db/migrate/add_color_palette_to_parallex_cms_commerce.rb"
          migration_template "add_materials_and_quote_contact.rb.tt", "db/migrate/add_materials_and_quote_contact_to_parallex_cms_commerce.rb"
          migration_template "add_choice_and_quote_settings.rb.tt", "db/migrate/add_choice_and_quote_settings_to_parallex_cms_commerce.rb"
          migration_template "add_paypal.rb.tt", "db/migrate/add_paypal_to_parallex_cms_commerce.rb"
          migration_template "add_return_rules.rb.tt", "db/migrate/add_return_rules_to_parallex_cms_commerce.rb"
          migration_template "add_shop_wording.rb.tt", "db/migrate/add_shop_wording_to_parallex_cms_commerce.rb"
          migration_template "add_material_joins.rb.tt", "db/migrate/add_material_joins_to_parallex_cms_commerce.rb"
          migration_template "add_shipping_choice.rb.tt", "db/migrate/add_shipping_choice_to_parallex_cms_commerce.rb"
        end

        def copy_stripe_initializer
          template "stripe_initializer.rb.tt", "config/initializers/parallex_cms_commerce_stripe.rb"
        end

        def mount_engine_route
          route 'mount ParallexCms::Commerce::Engine => "/shop"'
        end

        def ensure_active_storage
          say "Checking Active Storage is installed (this engine stores product photos via has_many_attached)...", :yellow
          rails_command "active_storage:install" if Dir.glob("db/migrate/*active_storage*").empty?
        end

        def print_post_install
          say "\nparallex_cms-commerce installed.", :green
          say "  1. Run migrations: bin/rails db:migrate"
          say "  2. Set STRIPE_SECRET_KEY and STRIPE_WEBHOOK_SECRET in your .env (https://dashboard.stripe.com/apikeys)"
          say "  3. Add products, options and photos at /shop/admin/products (needs the auth engine's login),"
          say "     or from the Rails console or a seed:"
          say "       p = ParallexCms::Commerce::Product.create!(name: \"...\", base_price_cents: 9900)"
          say "       p.variants.create!(options: { \"Color\" => \"...\" }, stock_quantity: 5)"
          say "  4. Visit /shop\n\n"
        end
      end
    end
  end
end
