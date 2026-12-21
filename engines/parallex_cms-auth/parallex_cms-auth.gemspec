# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "parallex_cms-auth"
  spec.version = "0.1.0"
  spec.authors = ["Troy M. Pearsall"]
  spec.email = ["troy@parallexllc.com"]

  spec.summary = "Site-operator authentication Rails Engine for parallex_cms"
  spec.description = "Single-admin (or small-team) sign-in for a generated site's own operator -- " \
    "the person managing bookings, orders, products. Real Rails 8 has_secure_password auth (no " \
    "Devise, no third-party gem), the same pattern proven end-to-end in doayni's own registration " \
    "before being generalized here. Not public registration -- parallex_cms new seeds the first " \
    "admin account from --admin-email; there is no public signup form."
  spec.homepage = "https://github.com/tmpearsall/parallexllc_cms"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.files = Dir["{app,config,db,lib}/**/*", "LICENSE", "Rakefile", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.1"
  spec.add_dependency "bcrypt", "~> 3.1"
end
