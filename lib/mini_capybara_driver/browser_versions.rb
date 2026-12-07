# frozen_string_literal: true

require "json"

module MiniCapybaraDriver
  module BrowserVersions
    MANIFEST = JSON.parse(File.read(File.join(__dir__, "browser_versions.json")), freeze: true)
    private_constant :MANIFEST

    def self.[](browser) = MANIFEST.fetch(browser)
  end
end
