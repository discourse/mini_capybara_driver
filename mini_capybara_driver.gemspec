# frozen_string_literal: true

require_relative "lib/mini_capybara_driver/version"

Gem::Specification.new do |spec|
  spec.name = "mini_capybara_driver"
  spec.version = MiniCapybaraDriver::VERSION
  spec.authors = ["Discourse"]
  spec.summary = "Capybara driver for Chromium, Edge, Firefox, Safari, and WebKitGTK"
  spec.homepage = "https://github.com/discourse/mini_capybara_driver"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"
  spec.bindir = "exe"
  spec.executables = %w[mini_capybara_driver]
  spec.files = Dir["lib/**/*.{rb,js,json}"] + %w[exe/mini_capybara_driver LICENSE.txt README.md docs/configuration.md]
  spec.add_dependency "base64", ">= 0.2"
  spec.add_dependency "capybara", "~> 3.40"
  spec.add_dependency "mini_mime", "~> 1.0"
  spec.add_dependency "rubyzip", "~> 3.0"
  spec.add_dependency "websocket-driver", "~> 0.7"
end
