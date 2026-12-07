# frozen_string_literal: true

require_relative "web_driver"

module MiniCapybaraDriver
  class SafariDriver < WebDriver
    def supports_downloads? = !@download_directory.nil?

    private

    def browser_name = "Safari"
    def browser_capabilities = { browserName: "safari" }
    def native_file_selection? = false

    def build_connection
      WebDriverConnection.new(@endpoint, executable_path: @driver_path || "/usr/bin/safaridriver")
    end

    def keyboard_chord(key)
      chord, input = super
      return chord, input if !%i[home end].include?(input)

      [[*chord, :meta], input == :home ? :left : :right]
    end
  end
end
