# frozen_string_literal: true

# Loads the pages engine's real models against in-memory SQLite, built from its own migration template.
require "erb"
require "rails"
require "active_record"

engine_root = File.expand_path("../../engines/osparna_cms-pages", __dir__)
$LOAD_PATH.unshift(File.join(engine_root, "lib"))

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:") unless ActiveRecord::Base.connected?
ActiveRecord::Migration.verbose = false

source = ERB.new(File.read(File.join(engine_root, "lib/generators/osparna_cms/pages/templates/create_pages.rb.tt"))).result
Object.class_eval(source)
CreateOsparnaCmsPagesPages.new.change

require "osparna_cms/pages/coming_soon"
module OsparnaCms
  module Pages; end
end
models = File.join(engine_root, "app/models/osparna_cms/pages")
require File.join(models, "application_record.rb")
Dir[File.join(models, "*.rb")].sort.each { |file| require file }
require File.join(engine_root, "app/helpers/osparna_cms/pages/menu_helper.rb")

RSpec.configure do |config|
  config.around do |example|
    ActiveRecord::Base.transaction do
      example.run
      raise ActiveRecord::Rollback
    end
  end
end
