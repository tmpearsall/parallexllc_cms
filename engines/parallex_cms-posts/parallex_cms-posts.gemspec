# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "parallex_cms-posts"
  spec.version = "0.1.0"
  spec.authors = ["Troy M. Pearsall"]
  spec.email = ["troy@parallexllc.com"]

  spec.summary = "Blog posts with a sign-in admin area, as a Rails Engine for parallex_cms"
  spec.description = "Write, edit, publish and unpublish posts from a screen behind the site operator's " \
    "login (parallex_cms-auth). Public blog index, post pages and an Atom feed. Bodies are stored as " \
    "HTML and sanitized when shown. No developer needed to publish."
  spec.homepage = "https://github.com/tmpearsall/parallexllc_cms"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.files = Dir["{app,config,db,lib}/**/*", "LICENSE", "Rakefile", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.1"
end
