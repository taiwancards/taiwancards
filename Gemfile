# frozen_string_literal: true

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby "4.0.10"
gem "rails", "8.1.4.1"

gem "anthropic", require: false
gem "aws-sdk-s3", require: false
gem "bcrypt"
gem "bootsnap", require: false
gem "dsprb", "~> 2.1", ">= 2.1.1"
gem "dtwrb", "~> 1.2"
gem "fastimage", require: false
gem "importmap-rails"
gem "json", ">= 3.0"
gem "nokolexbor", require: false
gem "omniauth-google-oauth2"
gem "omniauth-rails_csrf_protection"
gem "pg"
gem "propshaft"
gem "puma"
gem "rack-brotli", "~> 2.0"
gem "rails-i18n"
gem "rexml", require: false
gem "roo", require: false
gem "slim-rails"
gem "solid_cache"
gem "stimulus-rails"
gem "tailwindcss-rails"
gem "turbo-rails"
gem "twfilter", "~> 0.2"
gem "tzinfo-data", platforms: %i[ windows jruby ]

group :development, :test do
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "dotenv-rails"
  gem "factory_bot_rails"
  gem "rspec-rails"
  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "letter_opener_web"
  gem "slim_lint", require: false
  gem "web-console", require: false
end

group :test do
  gem "parallel_tests"
  gem "shoulda-matchers"
  gem "simplecov", require: false
end
