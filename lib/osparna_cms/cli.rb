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
    def new(app_name)
      AppGenerator.new(app_name: app_name, engines: options[:with], path: options[:path]).call
    end

    desc "engines", "List available engines"
    def engines
      OsparnaCms::ENGINES.each_key { |name| puts "  #{name}" }
    end
  end
end
