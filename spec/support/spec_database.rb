# frozen_string_literal: true

require "active_record"

# One place that decides which database the engine specs run on. In-memory SQLite unless SPEC_DATABASE_URL
# is set, e.g. postgres://localhost/cms_spec or mysql2://root@localhost/cms_spec (bundle with
# BUNDLE_WITH=other_databases so that database's driver is there). The database named is a throwaway one:
# every table in it is dropped, once, before the first spec support file builds its own.
unless ActiveRecord::Base.connected?
  if ENV["SPEC_DATABASE_URL"].to_s.strip.empty?
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  else
    ActiveRecord::Base.establish_connection(ENV.fetch("SPEC_DATABASE_URL"))
    scratch = ActiveRecord::Base.connection
    scratch.disable_referential_integrity { scratch.tables.each { |table| scratch.drop_table(table, if_exists: true, force: :cascade) } }
  end
end
