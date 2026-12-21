# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "parallex_cms-commerce"
  spec.version = "0.1.0"
  spec.authors = ["Troy M. Pearsall"]
  spec.email = ["troy@parallexllc.com"]

  spec.summary = "Products, variants, cart, and Stripe Checkout Rails Engine for parallex_cms"
  spec.description = "Real e-commerce, not a page builder: a product can have variants along " \
    "more than one axis (a wig's color and length, a print's color) or none at all, a cart " \
    "survives across requests via session, and checkout hands off entirely to Stripe's own " \
    "hosted Checkout page -- no card data ever touches this app."
  spec.homepage = "https://github.com/tmpearsall/parallexllc_cms"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.files = Dir["{app,config,db,lib}/**/*", "LICENSE", "Rakefile", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.1"
  spec.add_dependency "stripe", "~> 13.0"
  # The catalog import reads CSV; csv stops being a default gem in Ruby 3.4.
  spec.add_dependency "csv"
end
