# frozen_string_literal: true

# Loads the commerce engine's real models against an in-memory SQLite database whose tables are
# built from the engine's own migration templates, so a spec fails if a model and its migration
# drift apart. No Rails app is booted.
#
# One stand-in: Active Storage is a Rails framework with its own tables, so `has_many_attached`
# is made a no-op here. Photo behavior is not covered by these specs.

require "erb"
require "rails"
require "active_record"

engine_root = File.expand_path("../../engines/parallex_cms-commerce", __dir__)
$LOAD_PATH.unshift(File.join(engine_root, "lib"))
require "parallex_cms/commerce"

require_relative "spec_database"
ActiveRecord::Migration.verbose = false

ActiveRecord::Base.singleton_class.class_eval do
  def has_many_attached(*); end

  # A file that is never there, so a spec can say a download is or is not attached.
  def has_one_attached(name, **)
    empty = Class.new { def attached? = false }.new
    define_method(name) { empty }
  end
end

templates = File.join(engine_root, "lib/generators/parallex_cms/commerce/templates")

%w[products variants carts cart_items orders order_items quote_requests shop_settings].each do |name|
  source = ERB.new(File.read(File.join(templates, "create_#{name}.rb.tt"))).result
  Object.class_eval(source)
  Object.const_get("CreateParallexCmsCommerce#{name.split('_').map(&:capitalize).join}").new.change
end

# Shipping, tax, coupons, refunds, reviews and categories come from one add-on migration.
Object.class_eval(ERB.new(File.read(File.join(templates, "add_store_features.rb.tt"))).result)
Object.class_eval(ERB.new(File.read(File.join(templates, "add_api_keys.rb.tt"))).result)
AddStoreFeaturesToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_seo_to_products.rb.tt"))).result)
AddSeoToParallexCmsCommerceProducts.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_color_palette.rb.tt"))).result)
AddColorPaletteToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_materials_and_quote_contact.rb.tt"))).result)
AddMaterialsAndQuoteContactToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_choice_and_quote_settings.rb.tt"))).result)
AddChoiceAndQuoteSettingsToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_paypal.rb.tt"))).result)
AddPaypalToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_return_rules.rb.tt"))).result)
AddReturnRulesToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_shop_wording.rb.tt"))).result)
AddShopWordingToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_material_joins.rb.tt"))).result)
AddMaterialJoinsToParallexCmsCommerce.new.up
Object.class_eval(ERB.new(File.read(File.join(templates, "add_shipping_choice.rb.tt"))).result)
AddShippingChoiceToParallexCmsCommerce.new.up

models = File.join(engine_root, "app/models/parallex_cms/commerce")
require File.join(models, "application_record.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/pricing.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/product_seo.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/pirate_ship_export.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/tracking_import.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/paypal_client.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/refunder.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/importers.rb")
require File.join(engine_root, "app/services/parallex_cms/commerce/catalog_import.rb")
Dir[File.join(models, "*.rb")].sort.each { |file| require file }

# Each example runs in a transaction that is rolled back, so examples cannot see each other's rows.
RSpec.configure do |config|
  config.around do |example|
    ActiveRecord::Base.transaction do
      example.run
      raise ActiveRecord::Rollback
    end
  end
end
