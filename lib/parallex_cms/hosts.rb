# frozen_string_literal: true

module ParallexCms
  # Where a generated site will run. The buyer picks this, along with their own domain, when they
  # create the site. Nothing else in the generated app depends on the choice: the site reads its
  # settings from environment variables, which every host can set.
  module Hosts
    NAMES = %w[render docker other].freeze

    LABELS = {
      "render" => "Render (writes a render.yaml you point Render at)",
      "docker" => "Docker (any host, including a server of your own)",
      "other" => "Somewhere else (no host files; you get a list of settings to copy)"
    }.freeze

    # Always needed in production, on any host.
    BASE_SETTINGS = %w[RAILS_ENV=production SECRET_KEY_BASE RAILS_MASTER_KEY].freeze

    module_function

    def valid?(name)
      NAMES.include?(name.to_s)
    end

    def normalize(name)
      name.to_s.strip.downcase
    end

    # What to tell the person once the app is generated. Plain steps, and the two that stay human on
    # purpose: live DNS and any billing at the host.
    def final_steps(host, domain:, app_name:, secrets: [], database: "sqlite3")
      sqlite = ParallexCms::Databases.sqlite?(database)
      case host
      when "render"
        "To publish: push this to a GitHub repo, then Render -> New -> Blueprint -> point at it " \
        "(render.yaml is already there#{render_database_note(database)}). Add the CNAME Render shows you at your domain's registrar -- " \
        "that last step is a human one, on purpose (it's live DNS and real billing, not something " \
        "this tool touches for you)."
      when "docker"
        <<~TEXT.chomp
          To publish: the app already has a Dockerfile (Rails writes one). On any host that runs Docker:
            1. Build it:  docker build -t #{app_name} .
            2. Run it with the settings below#{sqlite ? ' and a volume kept across restarts, because the data
               lives in the storage folder' : ' (DATABASE_URL is your database connection string, with its username and password)'}:
               docker run -d -p 80:80 #{sqlite ? "-v #{app_name}-data:/rails/storage " : ''}#{settings_flags(secrets)} #{app_name}
            3. Point #{domain} at that host at your domain's registrar. That step is yours, on purpose
               (it's live DNS, not something this tool touches).
          Your own server: the site must be served over HTTPS (sign-in and Stripe need it). The app does not
          force it. Put a proxy in front that handles HTTPS, or see Thruster's TLS_DOMAIN setting (the
          Dockerfile starts Thruster) and publish port 443 too.
          Not tested on a real host yet; check the volume path and the HTTPS step against the Dockerfile
          and Thruster's own docs.
        TEXT
      else
        <<~TEXT.chomp
          To publish: put the app on any host that runs Rails 8, then point #{domain} at it at your
          domain's registrar (that step is yours, on purpose). Set these where the host keeps settings:
          #{(BASE_SETTINGS + secrets).map { |s| "  #{s}" }.join("\n")}
          RAILS_MASTER_KEY is the contents of config/master.key. #{sqlite ? 'Keep the storage folder between
          restarts, because the data lives there.' : 'DATABASE_URL is your database connection string, for example ' + ParallexCms::Databases::EXAMPLES.fetch(ParallexCms::Databases.normalize(database)) + '.'} Start with: bin/rails db:prepare && bin/rails server
          Serve it over HTTPS (sign-in and Stripe need it); the app does not force it, so a proxy or the
          host must. Self-hosting is fine: nothing in the app depends on a particular host.
        TEXT
      end
    end

    def render_database_note(database)
      case ParallexCms::Databases.normalize(database)
      when "postgresql" then ", and it creates a Render Postgres database for the site"
      when "mysql" then ". Render has no managed MySQL: set DATABASE_URL to your own MySQL server in the dashboard"
      else ""
      end
    end

    def settings_flags(secrets)
      (BASE_SETTINGS + secrets).map { |s| s.include?("=") ? "-e #{s}" : "-e #{s}=..." }.join(" ")
    end
  end
end
