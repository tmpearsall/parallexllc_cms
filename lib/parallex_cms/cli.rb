# frozen_string_literal: true

require "thor"

module ParallexCms
  # `parallex_cms new <client_name> --with try-on stripe` -- the whole point of this tool
  # in one command. What comes out the other end is a real, ordinary Rails app in
  # ./<client_name>, not a config file or a hosted tenant. Hawthorne (or anyone) can
  # `cd` into it, run it, deploy it, and never touch this gem again.
  class CLI < Thor
    desc "new APP_NAME", "Generate a new, standalone Rails app for a client site"
    method_option :with, type: :array, default: [],
      desc: "Engines to mount, e.g. --with try-on. Available: #{ParallexCms::ENGINES.keys.join(', ')}"
    method_option :path, type: :string, default: ".",
      desc: "Directory to generate the app into"
    method_option :domain, type: :string,
      desc: "The real domain this site will be deployed at, e.g. yourwigshop.com -- wired into " \
        "production's host-authorization allowlist and every _url helper (mailers, Stripe " \
        "redirect URLs, canonical links)."
    method_option :host, type: :string,
      desc: "Where the site will run: #{ParallexCms::Hosts::NAMES.join(', ')}. Only render gets a host file " \
        "(render.yaml); the others get plain steps. Asked for if left out."
    method_option :database, type: :string, default: "sqlite3",
      desc: "The database: #{ParallexCms::Databases::NAMES.join(', ')}. SQLite is a file and needs nothing. For the others the " \
        "site reads its connection string (with username and password) from the DATABASE_URL setting; nothing is written to a file."
    method_option :admin_email, type: :string, default: nil,
      desc: "Seeds the site operator's account with this email (only used if --with auth)."
    method_option :customer_accounts, type: :boolean, default: false,
      desc: "Let shoppers make an account (sign in, order history, saved address) using Devise. Needs --with commerce."
    method_option :coming_soon, type: :boolean, default: false,
      desc: "Start the site hidden behind a coming-soon announcement. Needs --with pages. The owner turns it " \
        "off at /manage/settings when ready."
    method_option :palette, type: :string, default: nil,
      desc: "A seed hex color (e.g. --palette '#4169ff') -- writes a real, distinct color palette " \
        "into app/assets/stylesheets/palette.css instead of leaving the app unstyled default Rails."
    def new(app_name)
      domain = options[:domain].to_s.strip
      host = ParallexCms::Hosts.normalize(options[:host])
      domain = ask("What domain will this site be deployed at (for example yourwigshop.com)?").to_s.strip if domain.empty? && interactive?
      host = ask_host if host.empty? && interactive?
      raise ParallexCms::Error, "Missing --domain (the real domain this site will be deployed at)." if domain.empty?
      raise ParallexCms::Error, "Missing --host. Choose one of: #{ParallexCms::Hosts::NAMES.join(', ')}." if host.empty?

      AppGenerator.new(app_name: app_name, engines: options[:with], path: options[:path],
        domain: domain, host: host, database: options[:database], admin_email: options[:admin_email], palette: options[:palette],
        customer_accounts: options[:customer_accounts], coming_soon: options[:coming_soon]).call
    end

    no_commands do
      def interactive?
        $stdin.tty?
      end

      def open_browser(url)
        opener = RbConfig::CONFIG["host_os"].match?(/darwin/) ? "open" : "xdg-open"
        system(opener, url, out: File::NULL, err: File::NULL)
      end

      def ask_host
        puts "Where will this site run?"
        ParallexCms::Hosts::NAMES.each_with_index { |name, i| puts "  #{i + 1}. #{ParallexCms::Hosts::LABELS.fetch(name)}" }
        answer = ask("Type a number or a name:").to_s.strip
        answer.match?(/\A\d+\z/) ? ParallexCms::Hosts::NAMES[answer.to_i - 1].to_s : ParallexCms::Hosts.normalize(answer)
      end
    end

    desc "builder", "Open the site builder as a page in your browser (this computer only)"
    method_option :port, type: :numeric, default: 4567, desc: "Port to listen on"
    method_option :path, type: :string, default: nil, desc: "Folder new sites are made in (default ~/parallex_sites)"
    method_option :open, type: :boolean, default: true, desc: "Open the page in your browser"
    def builder
      app = options[:path] ? LocalApp.new(default_path: File.expand_path(options[:path])) : LocalApp.new
      server = LocalServer.new(app, port: options[:port])
      puts "Site builder is running at #{server.url}\nPress Ctrl-C to stop it."
      open_browser(server.url) if options[:open]
      trap("INT") { server.stop }
      server.run
    end

    desc "engines", "List available engines"
    def engines
      ParallexCms::ENGINES.each_key { |name| puts "  #{name}" }
    end

    desc "palette HEX", "Preview the CSS custom-property palette a seed color would generate"
    def palette(hex)
      puts ParallexCms::Palette.to_css(hex)
    end
  end
end
