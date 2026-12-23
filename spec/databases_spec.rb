# frozen_string_literal: true

RSpec.describe ParallexCms::Databases do
  it "offers sqlite3, postgresql and mysql, and defaults to sqlite" do
    expect(described_class::NAMES).to eq(%w[sqlite3 postgresql mysql])
    expect(described_class.normalize("")).to eq("sqlite3")
    expect(described_class.normalize(nil)).to eq("sqlite3")
  end

  it "accepts the usual spellings" do
    expect(described_class.normalize("Postgres")).to eq("postgresql")
    expect(described_class.normalize("mysql2")).to eq("mysql")
    expect(described_class.normalize("MariaDB")).to eq("mysql")
    expect(described_class.valid?("oracle")).to be(false)
  end

  it "has a label for every database" do
    expect(described_class::LABELS.keys).to match_array(described_class::NAMES)
  end

  describe "in the generated site" do
    let(:generator) do
      lambda do |database, host = "render"|
        ParallexCms::AppGenerator.new(app_name: "my_shop", engines: [], path: ".", domain: "shop.test", host: host, database: database)
      end
    end

    it "gives SQLite a disk and no database service" do
      g = generator.call("sqlite3")
      expect(g.send(:render_disk_block)).to include("my_shop-data")
      expect(g.send(:render_databases_block)).to eq("")
      expect(g.send(:database_secret)).to eq([])
    end

    it "gives Render Postgres a database and no disk, and no secret to set" do
      g = generator.call("postgresql")
      expect(g.send(:render_disk_block)).to eq("")
      expect(g.send(:render_databases_block)).to include("my-shop-db")
      expect(g.send(:render_database_env)).to include("fromDatabase", "connectionString")
      expect(g.send(:database_secret)).to eq([])
    end

    it "asks the owner for DATABASE_URL for MySQL and for Postgres off Render" do
      expect(generator.call("mysql").send(:database_secret)).to eq(["DATABASE_URL"])
      expect(generator.call("postgresql", "docker").send(:database_secret)).to eq(["DATABASE_URL"])
      expect(generator.call("mysql").send(:render_disk_block)).to eq("")
    end

    it "refuses an unknown database" do
      expect { generator.call("oracle").call }.to raise_error(ParallexCms::Error, /Unknown database/)
    end
  end

  describe "the steps for the owner" do
    it "keeps the storage volume only for SQLite" do
      sqlite = ParallexCms::Hosts.final_steps("docker", domain: "s.test", app_name: "s")
      server = ParallexCms::Hosts.final_steps("docker", domain: "s.test", app_name: "s", database: "postgresql", secrets: ["DATABASE_URL"])
      expect(sqlite).to include("-v s-data:/rails/storage")
      expect(server).not_to include("/rails/storage")
      expect(server).to include("-e DATABASE_URL=...", "username and password")
    end

    it "shows an example connection string on other hosts, without a real value" do
      text = ParallexCms::Hosts.final_steps("other", domain: "s.test", app_name: "s", database: "mysql", secrets: ["DATABASE_URL"])
      expect(text).to include("mysql2://USER:PASSWORD@HOST:3306/DATABASE")
    end

    it "says plainly that Render has no managed MySQL" do
      expect(ParallexCms::Hosts.final_steps("render", domain: "s.test", app_name: "s", database: "mysql")).to include("no managed MySQL")
    end
  end

  describe "SiteSpec" do
    let(:base) { { name: "shop", domain: "shop.test", host: "other" } }

    it "defaults to SQLite and leaves the flag off the command line" do
      spec = ParallexCms::SiteSpec.new(**base)
      expect(spec.database).to eq("sqlite3")
      expect(spec.to_argv).not_to include("--database")
    end

    it "passes another database on the command line and rejects an unknown one" do
      expect(ParallexCms::SiteSpec.new(**base, database: "postgres").to_argv).to include("--database", "postgresql")
      expect(ParallexCms::SiteSpec.new(**base, database: "oracle").errors.join).to match(/Pick a database/)
    end
  end
end
