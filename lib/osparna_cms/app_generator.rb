# frozen_string_literal: true

require "fileutils"

module OsparnaCms
  # Runs the real `rails new` command (no bespoke app skeleton to maintain -- Rails
  # already generates a correct, current Rails app; reinventing that would be exactly
  # the kind of platform lock-in this tool exists to avoid), then mounts each
  # requested engine by adding it to the generated app's Gemfile and running that
  # engine's own install generator.
  class AppGenerator
    def initialize(app_name:, engines:, path:)
      @app_name = app_name
      @engines = engines
      @app_path = File.expand_path(File.join(path, app_name))
    end

    def call
      unknown = @engines - OsparnaCms::ENGINES.keys
      raise OsparnaCms::Error, "Unknown engine(s): #{unknown.join(', ')}. Run `osparna_cms engines` to list available ones." if unknown.any?

      run_rails_new
      @engines.each { |name| mount_engine(name) }

      puts "\nDone. #{@app_name} is a real Rails app -- cd into it and run it like any other:"
      puts "  cd #{@app_name} && bin/rails server"
    end

    private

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

      Dir.chdir(@app_path) do
        system("bundle", "install", exception: true)
        system("bin/rails", "generate", engine[:generator], exception: true)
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
