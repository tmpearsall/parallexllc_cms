# frozen_string_literal: true

require "fileutils"

module ParallexCms
  # Runs the real `rails new` command (no bespoke app skeleton to maintain -- Rails
  # already generates a correct, current Rails app; reinventing that would be exactly
  # the kind of platform lock-in this tool exists to avoid), then mounts each
  # requested engine by adding it to the generated app's Gemfile and running that
  # engine's own install generator.
  class AppGenerator
    def initialize(app_name:, engines:, path:, domain:, host: "other", database: "sqlite3", admin_email: nil, palette: nil, customer_accounts: false,
                   coming_soon: false)
      @app_name = app_name
      @engines = engines
      @app_path = File.expand_path(File.join(path, app_name))
      @domain = domain.to_s.strip
      @host = ParallexCms::Hosts.normalize(host)
      @database = ParallexCms::Databases.normalize(database)
      @admin_email = admin_email
      @palette = palette
      @customer_accounts = customer_accounts
      @coming_soon = coming_soon
    end

    def call
      unknown = @engines - ParallexCms::ENGINES.keys
      raise ParallexCms::Error, "Unknown engine(s): #{unknown.join(', ')}. Run `parallex_cms engines` to list available ones." if unknown.any?
      raise ParallexCms::Error, "Unknown host \"#{@host}\". Choose one of: #{ParallexCms::Hosts::NAMES.join(', ')}." unless ParallexCms::Hosts.valid?(@host)
      raise ParallexCms::Error, "Unknown database \"#{@database}\". Choose one of: #{ParallexCms::Databases::NAMES.join(', ')}." unless ParallexCms::Databases.valid?(@database)
      raise ParallexCms::Error, "Missing --domain -- every generated app needs to know where it's actually deployed " \
        "(production's host-authorization allowlist, and every _url helper: mailers, Stripe redirect URLs, canonical links)." if @domain.empty?

      raise ParallexCms::Error, "Customer accounts need the commerce engine (--with commerce)." if @customer_accounts && !@engines.include?("commerce")
      raise ParallexCms::Error, "--coming-soon needs the pages engine (--with pages)." if @coming_soon && !@engines.include?("pages")

      run_rails_new
      configure_database
      configure_domain
      generate_seo_layout
      @engines.each { |name| mount_engine(name) }
      add_customer_accounts if @customer_accounts
      generate_palette unless @palette.to_s.strip.empty?
      generate_base_styles
      generate_render_blueprint if @host == "render"

      puts "\nDone. #{@app_name} is a real Rails app -- cd into it and run it like any other:"
      puts "  cd #{@app_name} && bin/rails server"
      puts "\n#{ParallexCms::Hosts.final_steps(@host, domain: @domain, app_name: @app_name,
        secrets: (database_secret + @engines.flat_map { |name| ENGINE_SECRETS.fetch(name, []) }).uniq, database: @database)}"
    end

    private

    # Wires the real deployment domain into what Rails itself uses it for -- not a custom
    # app-level constant engines have to know to reference, just the two stock config
    # points every _url helper (mailers, Stripe redirect URLs, canonical links) and
    # production's DNS-rebinding protection already read from.
    def configure_domain
      puts "Configuring domain: #{@domain}"
      insert_after_configure_block("config/environments/production.rb",
        "  config.hosts = [\"#{@domain}\", /.*\\.#{Regexp.escape(@domain)}/]\n" \
        "  config.action_mailer.default_url_options = { host: \"#{@domain}\" }\n")
      insert_after_configure_block("config/environments/development.rb",
        "  config.action_mailer.default_url_options = { host: \"localhost\", port: 3000 }\n")
    end

    # Real automation stops here, deliberately: this file gets the app to the point of a single
    # Render dashboard click. It does NOT call Render's API to actually create/bill a service, and
    # it does NOT touch DNS at any registrar -- both are hard-to-reverse, real-money/real-DNS
    # actions that should go through a human clicking "Deploy" and adding a CNAME themselves, not a
    # generated app's default config. Same shape as doayni/oluwadi/osparna's own render.yaml files
    # (Render -> New -> Blueprint -> point at the repo), just templated per generated app instead
    # of hand-written each time. Rails 8's own `rails new` default (SQLite3 + Solid Queue/Cache/
    # Cable, no external DB service needed) -- disk mount path is Render's own runtime path and may
    # need adjusting; this is a real starting point for a human to review, not a guaranteed-correct
    # unattended deploy.
    # Secrets each engine reads from ENV. They go into render.yaml as empty `sync: false` slots so
    # Render asks for the value at setup; the value is never written to any file.
    ENGINE_SECRETS = {
      "commerce" => %w[STRIPE_SECRET_KEY STRIPE_WEBHOOK_SECRET PAYPAL_CLIENT_ID PAYPAL_CLIENT_SECRET PAYPAL_MODE PAYPAL_WEBHOOK_ID],
      "try-on" => %w[GEMINI_API_KEY],
      "posts" => %w[ANTHROPIC_API_KEY]
    }.freeze

    # The daily posting reminder is a Solid Queue recurring job; this runs the queue inside the web process.
    def queue_env_var
      return "" unless @engines.include?("posts")

      "      - key: SOLID_QUEUE_IN_PUMA\n        value: \"true\""
    end

    # The connection string (username and password included) is a setting, never a file. Render's own
    # Postgres fills it in by itself; every other non-SQLite database is set by the owner.
    def database_secret
      return [] if ParallexCms::Databases.sqlite?(@database)
      return [] if @host == "render" && @database == "postgresql"

      ["DATABASE_URL"]
    end

    def sqlite?
      ParallexCms::Databases.sqlite?(@database)
    end

    def render_db_name
      "#{@app_name.tr('_', '-')}-db"
    end

    def render_disk_block
      return "" unless sqlite?

      "    disk:\n      name: #{@app_name}-data\n      mountPath: /opt/render/project/src/storage   # verify against Render's actual runtime path\n      sizeGB: 1"
    end

    def render_databases_block
      return "" unless @database == "postgresql"

      "databases:\n  - name: #{render_db_name}\n    plan: basic-256mb\n    region: oregon           # keep in the same region as the site"
    end

    def render_database_env
      return "" unless @database == "postgresql"

      "      - key: DATABASE_URL\n        fromDatabase:\n          name: #{render_db_name}\n          property: connectionString"
    end

    # Rails reads one database per role (main, cache, queue, cable). For a server database the site is
    # given one connection string and all four roles share it, so one setting is all the owner supplies.
    def configure_database
      return if sqlite?

      path = File.join(@app_path, "config", "database.yml")
      content = File.read(path)
      index = content.index(/^production:/)
      raise ParallexCms::Error, "Couldn't find the production section in config/database.yml -- Rails' generated file shape may have changed." unless index

      production = <<~YAML
        production:
          primary: &primary_production
            <<: *default
            url: <%= ENV["DATABASE_URL"] %>
          cache:
            <<: *primary_production
            migrations_paths: db/cache_migrate
          queue:
            <<: *primary_production
            migrations_paths: db/queue_migrate
          cable:
            <<: *primary_production
            migrations_paths: db/cable_migrate
      YAML
      write_solid_tables_migration
      File.write(path, content[0...index] + "# In production the site reads ONE setting, DATABASE_URL, with the username and password in it\n" \
        "# (nothing secret is kept in this file). Main, cache, queue and cable share that database.\n" + production)
    end

    def render_database_comment
      case @database
      when "postgresql" then "A Render Postgres database holds the data; the site reads its connection string from DATABASE_URL, filled in by Render."
      when "mysql" then "Render has no managed MySQL: set DATABASE_URL (your MySQL connection string, with username and password) in the dashboard."
      else "Rails' SQLite3 default, no external DB service needed -- a persistent disk keeps the data across deploys."
      end
    end

    # Main, cache, queue and cable share one database, and Rails' db:prepare skips a role whose database
    # already has tables. So the job queue, cache and cable tables are made by an ordinary migration in the
    # main database instead, only if they are missing, so running it twice is safe.
    def write_solid_tables_migration
      FileUtils.mkdir_p(File.join(@app_path, "db", "migrate"))
      stamp = Time.now.utc.strftime("%Y%m%d%H%M%S")
      File.write(File.join(@app_path, "db", "migrate", "#{stamp}_create_solid_tables_in_the_main_database.rb"), <<~RUBY)
        # Made by parallex_cms. The site uses one database, so the job queue, cache and cable tables live
        # beside the site's own. Skips any that already exist.
        class CreateSolidTablesInTheMainDatabase < ActiveRecord::Migration[8.0]
          TABLES = { "queue" => "solid_queue_jobs", "cache" => "solid_cache_entries", "cable" => "solid_cable_messages" }.freeze

          def up
            TABLES.each do |name, table|
              next if table_exists?(table)

              file = Rails.root.join("db", "\#{name}_schema.rb")
              load file if File.exist?(file)
            end
          end

          def down; end
        end
      RUBY
    end

    def engine_secret_env_vars
      (database_secret + @engines.flat_map { |name| ENGINE_SECRETS.fetch(name, []) }).uniq.map do |key|
        "      - key: #{key}\n        sync: false           # set in the Render dashboard"
      end.join("\n")
    end

    def generate_render_blueprint
      puts "Writing render.yaml"
      File.write(File.join(@app_path, "render.yaml"), <<~YAML)
        # Render Blueprint for #{@domain} -- generated by parallex_cms. #{render_database_comment}
        # Review before using: names, regions and plan sizes may need adjusting
        # (and the disk mountPath, if there is a disk); this is a starting point, not a guaranteed-correct unattended deploy.
        #
        # To use: push this app to a GitHub repo, then Render -> New -> Blueprint -> point at it.
        # After it deploys, add the CNAME Render shows you at #{@domain}'s registrar -- that step is
        # deliberately manual (live DNS + real billing), not something this file or parallex_cms does
        # for you.
        services:
          - type: web
            name: #{@app_name}
            runtime: ruby
            plan: starter            # free spins down; starter is always-on
            region: oregon           # adjust to whatever region makes sense for you
            branch: main
            domains:
              - #{@domain}
              - www.#{@domain}
            healthCheckPath: /up
            buildCommand: "bundle install && bundle exec rails assets:precompile && bundle exec rails db:prepare"
            startCommand: "bundle exec puma -C config/puma.rb"
        #{render_disk_block}
            envVars:
              - key: RAILS_ENV
                value: production
              - key: RACK_ENV
                value: production
              - key: RAILS_LOG_TO_STDOUT
                value: "true"
              - key: RAILS_SERVE_STATIC_FILES
                value: "true"
              - key: SECRET_KEY_BASE
                generateValue: true
              - key: RAILS_MASTER_KEY
                sync: false           # value = local config/master.key, set in the Render dashboard
        #{queue_env_var}
        #{render_database_env}
        #{engine_secret_env_vars}
        #{render_databases_block}
      YAML
    end

    # Propshaft (Rails' default asset pipeline since 8.0) auto-includes every file under
    # app/assets/stylesheets via the `stylesheet_link_tag :app` manifest tag that `rails new`
    # already wires into the layout -- so dropping a new file here is enough, no manifest edit
    # needed. Kept as its own file, not appended into application.css, so regenerating a palette
    # later is a clean overwrite, not a diff against hand-written styles.
    # A starting design that uses the palette's colors, so a new site looks finished. It is the site's own file
    # to edit. application.css pulls in the palette (when there is one) and then the design.
    def generate_base_styles
      puts "Writing base styles"
      styles = File.join(@app_path, "app", "assets", "stylesheets")
      FileUtils.cp(File.expand_path("templates/parallex_base.css", __dir__), File.join(styles, "parallex_base.css"))
      imports = []
      imports << %(@import url("palette.css");) unless @palette.to_s.strip.empty?
      imports << %(@import url("parallex_base.css");)
      File.write(File.join(styles, "application.css"), "#{imports.join("\n")}\n")
    end

    def generate_palette
      puts "Generating palette from #{@palette}"
      path = File.join(@app_path, "app", "assets", "stylesheets", "palette.css")
      File.write(path, ParallexCms::Palette.to_css(@palette))
    end

    # Replaces Rails' own bare-bones application.html.erb with one that actually ranks:
    # real <title>/description via content_for with sane per-app defaults, a canonical link,
    # Open Graph/Twitter tags, and a base Organization JSON-LD block plus a `content_for
    # :jsonld` hook every page-level view can fill in with its own @type (Article,
    # BlogPosting, Product, etc.) -- the exact gap found and fixed by hand on oluwadi's blog
    # templates (2026-08-13): `rails new`'s stock layout has none of this, so every app this
    # generator produces was silently unindexable by default. Operator directive, same day:
    # "that needs to be the standard across the sites. they only work if they rank." Fixing
    # it here means every future generated app (including Hawthorne's) has it from the
    # first commit, not bolted on later per-app.
    def generate_seo_layout
      puts "Writing SEO-ready layout (title/description/canonical/OG/JSON-LD)"
      path = File.join(@app_path, "app", "views", "layouts", "application.html.erb")
      File.write(path, <<~ERB)
        <!DOCTYPE html>
        <html lang="en">
          <head>
            <% title = content_for?(:title) ? yield(:title) : "#{@app_name.tr('_', ' ').capitalize}" %>
            <% description = content_for?(:description) ? yield(:description) : "#{@app_name.tr('_', ' ').capitalize}" %>
            <% canonical = "https://#{@domain}" + request.fullpath.sub(/\\?.*/, "") %>
            <title><%= title %></title>
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <meta name="description" content="<%= description %>">
            <link rel="canonical" href="<%= canonical %>">
            <%= csrf_meta_tags %>
            <%= csp_meta_tag %>

            <%# Open Graph / Twitter -- per-page overrides via content_for :title / :description %>
            <meta property="og:type" content="website">
            <meta property="og:site_name" content="<%= respond_to?(:parallex_site_name) ? parallex_site_name("#{@app_name.tr('_', ' ').capitalize}") : "#{@app_name.tr('_', ' ').capitalize}" %>">
            <meta property="og:title" content="<%= title %>">
            <meta property="og:description" content="<%= description %>">
            <meta property="og:url" content="<%= canonical %>">
            <meta name="twitter:card" content="summary">
            <meta name="twitter:title" content="<%= title %>">
            <meta name="twitter:description" content="<%= description %>">
            <% if content_for?(:image) %>
              <meta property="og:image" content="<%= yield(:image) %>">
              <meta name="twitter:image" content="<%= yield(:image) %>">
            <% end %>

            <%# Base org-level structured data, every page. Per-page views add their own
                @type (Article, BlogPosting, Product, LocalBusiness, ...) via `content_for
                :jsonld` -- see [[oluwadi show_blog.html.erb]] for the pattern to copy. %>
            <%# When the owner has saved business details (pages engine), search engines get the local
                business, with its address and hours, in place of the plain organization. %>
            <% local_business = respond_to?(:parallex_local_business_jsonld) ? parallex_local_business_jsonld : nil %>
            <% if local_business %>
              <%= local_business %>
            <% else %>
              <%= tag.script type: "application/ld+json" do %>
                <%= raw({ "@context": "https://schema.org", "@type": "Organization",
                          name: "#{@app_name.tr('_', ' ').capitalize}", url: "https://#{@domain}",
                          description: description }.to_json) %>
              <% end %>
            <% end %>
            <%= yield(:jsonld) if content_for?(:jsonld) %>

            <%= stylesheet_link_tag "application", "data-turbo-track": "reload" %>
            <%= javascript_importmap_tags %>
          </head>

          <body>
            <%= yield %>
          </body>
        </html>
      ERB
    end

    def insert_after_configure_block(relative_path, lines)
      path = File.join(@app_path, relative_path)
      content = File.read(path)
      marker = "Rails.application.configure do\n"
      raise ParallexCms::Error, "Couldn't find '#{marker.strip}' in #{relative_path} -- Rails' generated file shape may have changed." unless content.include?(marker)

      File.write(path, content.sub(marker, marker + lines))
    end

    def run_rails_new
      puts "Generating Rails app: #{@app_name}"
      system("rails", "new", @app_path, "-d", @database, exception: true)
    end

    # Devise gives shoppers sign-up, email confirmation, sign-in and password reset. The generator
    # puts the Customer model in the shop's own app, as Devise expects.
    def add_customer_accounts
      puts "Adding customer accounts (Devise)"
      File.open(File.join(@app_path, "Gemfile"), "a") { |f| f.puts %(gem "devise") }
      Dir.chdir(@app_path) do
        system("bundle", "install", exception: true)
        system("bin/rails", "generate", "parallex_cms:commerce:customer_accounts", exception: true)
      end
    end

    def mount_engine(name)
      engine = ParallexCms::ENGINES.fetch(name)
      gem_path = local_engine_gem_path(engine[:gem])

      puts "Mounting engine: #{name}"
      File.open(File.join(@app_path, "Gemfile"), "a") do |f|
        f.puts
        f.puts %(gem "#{engine[:gem]}", path: "#{gem_path}")
      end

      generator_args = [engine[:generator]]
      generator_args << "--admin-email=#{@admin_email}" if name == "auth" && !@admin_email.to_s.strip.empty?
      generator_args << "--coming-soon" if name == "pages" && @coming_soon

      Dir.chdir(@app_path) do
        system("bundle", "install", exception: true)
        system("bin/rails", "generate", *generator_args, exception: true)
      end
    end

    # Engines live alongside this gem in the same repo (engines/<gem-name>/) for now --
    # a monorepo, common for a first-party engine collection. Once an engine is proven
    # out, publishing it as a real gem (or a git source) is a one-line Gemfile change,
    # not a rearchitecture.
    def local_engine_gem_path(gem_name)
      File.expand_path(File.join(__dir__, "..", "..", "engines", gem_name))
    end
  end
end
