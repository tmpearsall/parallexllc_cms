# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "parallex_cms-try_on"
  spec.version = "0.1.0"
  spec.authors = ["Troy M. Pearsall"]
  spec.email = ["troy@parallexllc.com"]

  spec.summary = "Virtual try-on Rails Engine for parallex_cms -- upload a photo, see a product on you"
  spec.description = "AI-composited virtual try-on (wigs, glasses, hats -- anything worn on the head " \
    "or face) using Google's Gemini image model. Started as a working standalone prototype for a " \
    "wig shop; generalized here into a reusable engine so any parallex_cms-generated site can mount it."
  spec.homepage = "https://github.com/tmpearsall/parallexllc_cms"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.files = Dir["{app,config,db,lib}/**/*", "LICENSE", "Rakefile", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 7.1"
  # Calls Gemini's REST API directly via Net::HTTP (same pattern as every other external
  # API integration in this session -- Census geocoder, NHGIS) rather than depending on
  # "google-genai" (an unofficial, 0.1.1 Ruby port with an unverified interface). The
  # official JS SDK Hawthorne used is itself just a wrapper over this same REST API.
end
