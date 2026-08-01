# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "osparna_cms-booking"
  spec.version = "0.1.0"
  spec.authors = ["tmpOsparna"]
  spec.email = ["troy@osparna.com"]

  spec.summary = "Single-resource appointment scheduling Rails Engine for osparna_cms"
  spec.description = "A weekly-hours calendar and appointment booking flow for a single resource " \
    "(one chair, one room, one consultant). Not tied to any one business -- a wig shop's " \
    "in-person fitting, a tutor's sessions, a consultant's calls all fit the same shape: " \
    "services with durations, recurring open hours, and appointments that can't overlap."
  spec.homepage = "https://github.com/Osparna/osparna_cms"
  spec.license = "Unlicense"
  spec.required_ruby_version = ">= 3.2.0"

  spec.files = Dir["{app,config,db,lib}/**/*", "LICENSE", "Rakefile", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.1"
end
