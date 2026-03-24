source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby "~> 3.2"

gem "rails", "~> 7.2"
gem "pg", "~> 1.5"
gem "puma", "~> 6.4"
gem "bootsnap", ">= 1.4.4", require: false

# Serialization
gem "blueprinter", "~> 1.1"

# Rack CORS for API access
gem "rack-cors"

group :development, :test do
  gem "rspec-rails", "~> 6.1"
  gem "factory_bot_rails", "~> 6.4"
  gem "faker", "~> 3.3"
  gem "shoulda-matchers", "~> 6.1"
  gem "database_cleaner-active_record", "~> 2.1"
  gem "byebug"
end

group :development do
  gem "annotate"
end

# Windows and JRuby need tzinfo data
gem "tzinfo-data", platforms: %i[ mingw mswin x64_mingw jruby ]
