# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "parallex_cms-pages"
  spec.version = "0.1.0"
  spec.authors = ["Troy M. Pearsall"]
  spec.email = ["troy@parallexllc.com"]

  spec.summary = "Static pages, a home page, a menu and a coming-soon mode, as a Rails Engine for parallex_cms"
  spec.description = "About, Contact, Returns and any other page the owner writes behind the sign-in " \
    "(parallex_cms-auth). One page is the home page. Pages can appear in the menu. A coming-soon switch " \
    "shows visitors an announcement while the owner builds the real site and previews it with a private link."
  spec.homepage = "https://github.com/tmpearsall/parallexllc_cms"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.files = Dir["{app,config,db,lib}/**/*", "LICENSE", "Rakefile", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.1"
end
