# frozen_string_literal: true

require "capybara"
require "date"
require "set"
require "time"

require_relative "mini_capybara_driver/version"
require_relative "mini_capybara_driver/node_reads"
require_relative "mini_capybara_driver/cdp_driver"
require_relative "mini_capybara_driver/bidi_browser"
require_relative "mini_capybara_driver/bidi_connection"
require_relative "mini_capybara_driver/bidi_driver"
require_relative "mini_capybara_driver/bidi_node"
require_relative "mini_capybara_driver/safari_driver"
require_relative "mini_capybara_driver/webkit_driver"

module MiniCapybaraDriver
  DRIVERS = {
    chromium: CDPDriver,
    edge: CDPDriver,
    firefox: BiDiDriver,
    safari: SafariDriver,
    webkit: WebKitDriver,
  }.freeze
  private_constant :DRIVERS

  def self.chromium_headless_mode
    return :shell unless ENV["CHROMIUM_HEADLESS_SHELL_PATH"].to_s.empty?
    return true unless ENV["CHROMIUM_PATH"].to_s.empty?

    require_relative "mini_capybara_driver/chromium_installation"
    ChromiumInstallation.new(headless_shell: true).installed? ? :shell : true
  rescue ChromiumInstallation::Error
    true
  end

  def self.register(name, browser:, **options, &configure)
    driver = DRIVERS.fetch(browser) do
      raise ArgumentError, "Unsupported browser #{browser.inspect}. Choose #{DRIVERS.keys.join(", ")}."
    end

    defaults =
      case browser
      when :edge
        { fresh_context_on_reset: true }
      when :safari
        { headless: false }
      else
        {}
      end
    configuration = defaults.merge(options)
    Capybara.register_driver(name) do |app|
      browser_options = configure ? configuration.merge(configure.call) : configuration
      headless_shell = browser_options[:headless] == :shell
      if headless_shell
        raise ArgumentError, "headless: :shell requires browser: :chromium" unless browser == :chromium

        browser_options = { persistent_profile: true, reuse_page: true }.merge(browser_options, headless: true)
      end
      unless browser_options.key?(:executable)
        case browser
        when :chromium
          require_relative "mini_capybara_driver/chromium_installation"
          executable = ChromiumInstallation.new(headless_shell:).path
          browser_options = browser_options.merge(executable:)
        when :edge
          require_relative "mini_capybara_driver/edge_installation"
          browser_options = browser_options.merge(executable: EdgeInstallation.executable)
        when :firefox
          unless browser_options[:endpoint]
            require_relative "mini_capybara_driver/firefox_installation"
            executable = FirefoxInstallation.new.installed_path
            browser_options = browser_options.merge(executable:) if executable
          end
        end
      end
      driver.new(app, **browser_options)
    end
  end
end
