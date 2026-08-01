# frozen_string_literal: true

require "fileutils"

module OsparnaCms
  # Runs the real `rails new` command (no bespoke app skeleton to maintain -- Rails
  # already generates a correct, current Rails app; reinventing that would be exactly
  # the kind of platform lock-in this tool exists to avoid), then mounts each
  # requested engine by adding it to the generated app's Gemfile and running that
  # engine's own install generator.
  class AppGenerator
    def initialize(app_name:, engines:, path:, domain:, admin_email: nil)
      @app_name = app_name
      @engines = engines
      @app_path = File.expand_path(File.join(path, app_name))
      @domain = domain.to_s.strip
      @admin_email = admin_email
    end

    def call
      unknown = @engines - OsparnaCms::ENGINES.keys
      raise OsparnaCms::Error, "Unknown engine(s): #{unknown.join(', ')}. Run `osparna_cms engines` to list available ones." if unknown.any?
      raise OsparnaCms::Error, "Missing --domain -- every generated app needs to know where it's actually deployed " \
        "(production's host-authorization allowlist, and every _url helper: mailers, Stripe redirect URLs, canonical links)." if @domain.empty?

      run_rails_new
      configure_domain
      @engines.each { |name| mount_engine(name) }

      puts "\nDone. #{@app_name} is a real Rails app -- cd into it and run it like any other:"
      puts "  cd #{@app_name} && bin/rails server"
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

    def insert_after_configure_block(relative_path, lines)
      path = File.join(@app_path, relative_path)
      content = File.read(path)
      marker = "Rails.application.configure do\n"
      raise OsparnaCms::Error, "Couldn't find '#{marker.strip}' in #{relative_path} -- Rails' generated file shape may have changed." unless content.include?(marker)

      File.write(path, content.sub(marker, marker + lines))
    end

    def run_rails_new
      puts "Generating Rails app: #{@app_name}"
      system("rails", "new", @app_path, exception: true)
    end

    def mount_engine(name)
      engine = OsparnaCms::ENGINES.fetch(name)
      gem_path = local_engine_gem_path(engine[:gem])

      puts "Mounting engine: #{name}"
      File.open(File.join(@app_path, "Gemfile"), "a") do |f|
        f.puts
        f.puts %(gem "#{engine[:gem]}", path: "#{gem_path}")
      end

      generator_args = [engine[:generator]]
      generator_args << "--admin-email=#{@admin_email}" if name == "auth" && !@admin_email.to_s.strip.empty?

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
