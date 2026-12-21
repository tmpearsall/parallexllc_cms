# frozen_string_literal: true

require_relative "lib/parallex_cms/version"

Gem::Specification.new do |spec|
  spec.name = "parallex_cms"
  spec.version = ParallexCms::VERSION
  spec.authors = ["Troy M. Pearsall"]
  spec.email = ["troy@parallexllc.com"]

  spec.summary = "Generates a standalone Rails app (page builder, Stripe, virtual try-on) as its output"
  spec.description = "A CLI that scaffolds a real, ordinary Rails application for a client site -- " \
    "not a hosted multi-tenant platform. Page construction, Stripe commerce, and a virtual " \
    "try-on feature ship as mountable Rails Engines on standard ActiveRecord naming " \
    "conventions, so what comes out is a codebase any Rails developer (including a first-time " \
    "one) can own and deploy independently, with no platform lock-in."
  spec.homepage = "https://github.com/tmpearsall/parallexllc_cms"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"
  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore .rspec spec/ .github/])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "thor", "~> 1.5"

  # For more information and examples about making a new gem, check out our
  # guide at: https://bundler.io/guides/creating_gem.html
end
