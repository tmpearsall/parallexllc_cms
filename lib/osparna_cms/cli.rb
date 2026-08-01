# frozen_string_literal: true

require "thor"

module OsparnaCms
  # `osparna_cms new <client_name> --with try-on stripe` -- the whole point of this tool
  # in one command. What comes out the other end is a real, ordinary Rails app in
  # ./<client_name>, not a config file or a hosted tenant. Hawthorne (or anyone) can
  # `cd` into it, run it, deploy it, and never touch this gem again.
  class CLI < Thor
    desc "new APP_NAME", "Generate a new, standalone Rails app for a client site"
    method_option :with, type: :array, default: [],
      desc: "Engines to mount, e.g. --with try-on. Available: #{OsparnaCms::ENGINES.keys.join(', ')}"
    method_option :path, type: :string, default: ".",
      desc: "Directory to generate the app into"
    method_option :domain, type: :string, required: true,
      desc: "The real domain this site will be deployed at, e.g. yourwigshop.com -- wired into " \
        "production's host-authorization allowlist and every _url helper (mailers, Stripe " \
        "redirect URLs, canonical links)."
    method_option :admin_email, type: :string, default: nil,
      desc: "Seeds the site operator's account with this email (only used if --with auth)."
    method_option :palette, type: :string, default: nil,
      desc: "A seed hex color (e.g. --palette '#4169ff') -- writes a real, distinct color palette " \
        "into app/assets/stylesheets/palette.css instead of leaving the app unstyled default Rails."
    def new(app_name)
      AppGenerator.new(app_name: app_name, engines: options[:with], path: options[:path],
        domain: options[:domain], admin_email: options[:admin_email], palette: options[:palette]).call
    end

    desc "engines", "List available engines"
    def engines
      OsparnaCms::ENGINES.each_key { |name| puts "  #{name}" }
    end

    desc "palette HEX", "Preview the CSS custom-property palette a seed color would generate"
    def palette(hex)
      puts OsparnaCms::Palette.to_css(hex)
    end
  end
end
