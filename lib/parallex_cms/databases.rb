# frozen_string_literal: true

module ParallexCms
  # Which database a generated site uses. The buyer picks; nothing else in the app assumes one.
  # The connection itself is never written to a file: the site reads one setting, DATABASE_URL
  # (for example postgres://user:password@host:5432/name), which every host can set. SQLite needs
  # no setting: it is a file in the storage folder.
  module Databases
    NAMES = %w[sqlite3 postgresql mysql].freeze

    LABELS = {
      "sqlite3" => "SQLite (a file on the server; nothing to set up)",
      "postgresql" => "PostgreSQL (you give the site a connection string)",
      "mysql" => "MySQL or MariaDB (you give the site a connection string)"
    }.freeze

    EXAMPLES = {
      "postgresql" => "postgres://USER:PASSWORD@HOST:5432/DATABASE",
      "mysql" => "mysql2://USER:PASSWORD@HOST:3306/DATABASE"
    }.freeze

    ALIASES = { "sqlite" => "sqlite3", "postgres" => "postgresql", "pg" => "postgresql", "mysql2" => "mysql",
                "mariadb" => "mysql" }.freeze

    module_function

    def normalize(name)
      key = name.to_s.strip.downcase
      key = "sqlite3" if key.empty?
      ALIASES.fetch(key, key)
    end

    def valid?(name)
      NAMES.include?(normalize(name))
    end

    def sqlite?(name)
      normalize(name) == "sqlite3"
    end
  end
end
