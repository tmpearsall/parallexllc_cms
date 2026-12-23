# frozen_string_literal: true

module ParallexCms
  # One validated description of a site to generate. The command line, the local app and a
  # hosted builder all fill one of these in, so they all check the same rules and say the same
  # plain things when something is missing.
  class SiteSpec
    NAME_FORMAT = /\A[a-z][a-z0-9_]*\z/
    DOMAIN_FORMAT = /\A([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}\z/i
    EMAIL_FORMAT = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
    HEX_FORMAT = /\A#?([0-9a-f]{3}|[0-9a-f]{6})\z/i

    attr_reader :name, :domain, :host, :database, :engines, :admin_email, :palette, :path, :customer_accounts, :coming_soon

    def initialize(name:, domain:, host:, database: "sqlite3", engines: [], admin_email: nil, palette: nil, path: ".", customer_accounts: false,
                   coming_soon: false)
      @name = name.to_s.strip
      @domain = domain.to_s.strip.downcase
      @host = ParallexCms::Hosts.normalize(host)
      @database = ParallexCms::Databases.normalize(database)
      @engines = Array(engines).map { |e| e.to_s.strip }.reject(&:empty?).uniq
      @admin_email = admin_email.to_s.strip
      @palette = palette.to_s.strip
      @customer_accounts = customer_accounts ? true : false
      @coming_soon = coming_soon ? true : false
      @path = path.to_s.strip.empty? ? "." : path.to_s.strip
    end

    # Plain-language problems, empty when the spec is good to build.
    def errors
      list = []
      list << "Give the site a name, using lowercase letters, numbers and underscores (for example my_site)." unless name.match?(NAME_FORMAT)
      list << "Enter the domain the site will live at (for example mysite.com)." unless domain.match?(DOMAIN_FORMAT)
      list << "Pick where the site will run: #{ParallexCms::Hosts::NAMES.join(', ')}." unless ParallexCms::Hosts.valid?(host)
      list << "Pick a database: #{ParallexCms::Databases::NAMES.join(', ')}." unless ParallexCms::Databases.valid?(database)
      unknown = engines - ParallexCms::ENGINES.keys
      list << "Unknown feature(s): #{unknown.join(', ')}. Available: #{ParallexCms::ENGINES.keys.join(', ')}." if unknown.any?
      list << "The posts feature needs the auth feature, so the owner can sign in to write." if engines.include?("posts") && !engines.include?("auth")
      list << "The pages feature needs the auth feature, so the owner can sign in to write." if engines.include?("pages") && !engines.include?("auth")
      list << "Customer accounts need the commerce feature." if customer_accounts && !engines.include?("commerce")
      list << "Launching as coming soon needs the pages feature, which shows the announcement." if coming_soon && !engines.include?("pages")
      list << "The admin email does not look like an email address." if !admin_email.empty? && !admin_email.match?(EMAIL_FORMAT)
      list << "The admin email only applies with the auth feature." if !admin_email.empty? && !engines.include?("auth")
      list << "The color should be a hex value such as #4169ff." if !palette.empty? && !palette.match?(HEX_FORMAT)
      list
    end

    def valid?
      errors.empty?
    end

    # The folder the generated app will be created in.
    def app_path
      File.expand_path(File.join(path, name))
    end

    # The arguments to `parallex_cms new`, so the spec and the command line can never disagree.
    def to_argv
      argv = ["new", name, "--domain", domain, "--host", host, "--path", path]
      argv += ["--database", database] unless ParallexCms::Databases.sqlite?(database)
      argv += ["--with", *engines] if engines.any?
      argv << "--customer-accounts" if customer_accounts
      argv << "--coming-soon" if coming_soon
      argv += ["--admin-email", admin_email] unless admin_email.empty?
      argv += ["--palette", palette.start_with?("#") ? palette : "##{palette}"] unless palette.empty?
      argv
    end
  end
end
