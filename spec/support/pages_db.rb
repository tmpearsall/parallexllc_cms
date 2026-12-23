# frozen_string_literal: true

# Loads the pages engine's real models against in-memory SQLite, built from its own migration template.
require "erb"
require "rails"
require "active_record"

engine_root = File.expand_path("../../engines/parallex_cms-pages", __dir__)
$LOAD_PATH.unshift(File.join(engine_root, "lib"))

require_relative "spec_database"
ActiveRecord::Migration.verbose = false

source = ERB.new(File.read(File.join(engine_root, "lib/generators/parallex_cms/pages/templates/create_pages.rb.tt"))).result
Object.class_eval(source)
CreateParallexCmsPagesPages.new.change
Object.class_eval(ERB.new(File.read(File.join(engine_root, "lib/generators/parallex_cms/pages/templates/add_business_details.rb.tt"))).result)
AddBusinessDetailsToParallexCmsPages.new.up
Object.class_eval(ERB.new(File.read(File.join(engine_root, "lib/generators/parallex_cms/pages/templates/add_identity.rb.tt"))).result)
AddIdentityToParallexCmsPages.new.up
Object.class_eval(ERB.new(File.read(File.join(engine_root, "lib/generators/parallex_cms/pages/templates/add_menu_links.rb.tt"))).result)
AddMenuLinksToParallexCmsPages.new.up
Object.class_eval(ERB.new(File.read(File.join(engine_root, "lib/generators/parallex_cms/pages/templates/add_name_beside_logo.rb.tt"))).result)
AddNameBesideLogoToParallexCmsPages.new.up

require "action_view"
require "parallex_cms/pages/coming_soon"
require "parallex_cms/pages/redirector"
require "parallex_cms/pages/sitemap"
module ParallexCms
  module Pages; end
end
models = File.join(engine_root, "app/models/parallex_cms/pages")
require File.join(models, "application_record.rb")
# Medium keeps its file with Active Storage, which these in-memory specs do not load. It is checked on a real
# generated site instead.
Dir[File.join(models, "*.rb")].sort.reject { |file| file.end_with?("/medium.rb") }.each { |file| require file }
module ParallexCms
  module Pages
    class Medium < ApplicationRecord
      self.table_name = "parallex_cms_pages_media"
    end
  end
end
require File.join(engine_root, "app/helpers/parallex_cms/pages/menu_helper.rb")
require File.join(engine_root, "app/helpers/parallex_cms/pages/business_helper.rb")
require File.join(engine_root, "app/helpers/parallex_cms/pages/identity_helper.rb")

RSpec.configure do |config|
  config.around do |example|
    ActiveRecord::Base.transaction do
      example.run
      raise ActiveRecord::Rollback
    end
  end
end
