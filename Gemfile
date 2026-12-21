# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in parallex_cms.gemspec
gemspec

gem "irb"
gem "rake", "~> 13.0"

gem "rspec", "~> 3.0"

# Engine specs load the real engine models against in-memory SQLite (see spec/support).
group :test do
  gem "activerecord", "~> 8.1"
  gem "rails", "~> 8.1"
  gem "sqlite3", ">= 2.1"
  gem "stripe", "~> 13.0"
end
