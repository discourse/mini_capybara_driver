# frozen_string_literal: true

require "capybara"
require "rack"

driver, chromium, chromedriver, playwright_cli, iterations = ARGV
unsandboxed = ENV["CAPYBARA_BENCHMARK_NO_SANDBOX"] == "1"

case driver
when "mini_capybara_driver"
  require "mini_capybara_driver"

  MiniCapybaraDriver.register(
    :benchmark,
    browser: :chromium,
    executable: chromium,
    reuse_page: true,
    block_service_workers: true,
  )
when "cuprite"
  require "capybara/cuprite"

  Capybara.register_driver(:benchmark) do |app|
    browser_options = unsandboxed ? { "no-sandbox" => nil } : {}
    Capybara::Cuprite::Driver.new(app, browser_path: chromium, headless: true, browser_options:)
  end
when "playwright"
  require "capybara-playwright-driver"

  Capybara.register_driver(:benchmark) do |app|
    Capybara::Playwright::Driver.new(
      app,
      browser_type: :chromium,
      executablePath: chromium,
      headless: true,
      playwright_cli_executable_path: playwright_cli,
    )
  end
when "selenium"
  require "selenium-webdriver"

  Capybara.register_driver(:benchmark) do |app|
    args = ["--headless"]
    args << "--no-sandbox" if unsandboxed
    options = Selenium::WebDriver::Chrome::Options.new(binary: chromium, args:)
    service = Selenium::WebDriver::Service.chrome(path: chromedriver)
    Capybara::Selenium::Driver.new(app, browser: :chrome, options:, service:)
  end
else
  abort "Unknown driver: #{driver}"
end

form = <<~HTML
  <!doctype html>
  <form action="/receipt" method="post">
    <label>Name <input name="name" required></label>
    <label>Color
      <select name="color">
        <option>Blue</option>
        <option>Green</option>
      </select>
    </label>
    <label><input type="checkbox" name="newsletter" value="yes"> Newsletter</label>
    <button>Save</button>
  </form>
HTML

app = lambda do |environment|
  request = Rack::Request.new(environment)
  if request.path_info == "/reset-page"
    return [200, { "content-type" => "text/html" }, ['<!doctype html><meta name="mini-capybara-reset" content="1">']]
  end

  body = form
  if request.post?
    fields = request.params.values_at("name", "color", "newsletter")
    body = %(<p id="receipt">#{Rack::Utils.escape_html(fields.join(" / "))}</p>)
  end
  [200, { "content-type" => "text/html; charset=utf-8" }, [body]]
end

Capybara.server = :puma, { Silent: true }
Capybara.default_max_wait_time = 5
session = Capybara::Session.new(:benchmark, app)
reset_url = "#{session.server.base_url}/reset-page" if driver == "mini_capybara_driver"

begin
  Integer(iterations).times do
    session.visit("/")
    session.fill_in("Name", with: "Ada Lovelace")
    session.select("Green", from: "Color")
    session.check("Newsletter")
    session.click_button("Save")
    unless session.has_css?("#receipt", exact_text: "Ada Lovelace / Green / yes")
      raise "The form did not submit the expected values"
    end
    if reset_url
      unless session.driver.with_page_reuse(reset_url:) { session.reset! }
        raise "Mini Capybara Driver did not reuse the page during reset"
      end
    else
      session.reset!
    end
  end
ensure
  session.quit
end
