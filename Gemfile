source "https://rubygems.org"

git_source(:github) { |repo| "https://github.com/#{repo}.git" }

# Rails
gem "rails", github: "rails/rails", branch: "main"
gem "ostruct"
gem "benchmark"

# Drivers
gem "sqlite3"
gem "pg", require: false
gem "mysql2", require: false
gem "redis", "~> 6.1"

# Deployment
gem "puma", "~> 8.0"

# Jobs
gem "resque", "~> 3.2.0"
gem "resque-pool", "~> 0.8.0"

# Assets
gem "propshaft", github: "rails/propshaft"
gem "importmap-rails", github: "rails/importmap-rails"

# Hotwire
gem "turbo-rails", github: "hotwired/turbo-rails"
gem "stimulus-rails"

# Rich text
gem "lexxy", "~> 1.0.4"

# Media handling
gem "image_processing", ">= 1.2"

# Telemetry
gem "sentry-ruby"
gem "sentry-rails"

# Other
gem "bcrypt"
gem "web-push"
gem "rqrcode"
gem "rails_autolink"
gem "geared_pagination"
gem "jbuilder"
gem "surfguard", github: "basecamp/surfguard" # The SSRF address policy behind RestrictedHTTP
gem "platform_agent"
gem "thruster"
gem "rubyzip", require: "zip"
gem "aws-sdk-s3", require: false

group :development, :test do
  gem "debug"
  gem "rubocop-rails-omakase", require: false
  gem "bundler-audit", require: false
  gem "faker", require: false
  gem "brakeman", require: false
end

group :development do
  gem "mailbin"
end

group :test do
  gem "capybara"
  gem "mocha"
  gem "selenium-webdriver"
  gem "webmock", require: false
end
