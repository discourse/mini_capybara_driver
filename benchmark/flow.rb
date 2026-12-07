# frozen_string_literal: true

started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

require "capybara"
require "json"
require "rack"

driver, chromium, chromedriver, playwright_cli, iterations = ARGV
unsandboxed = ENV["CAPYBARA_BENCHMARK_NO_SANDBOX"] == "1"
viewport = { width: 1400, height: 1400 }.freeze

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
    Capybara::Cuprite::Driver.new(
      app,
      browser_path: chromium,
      headless: true,
      browser_options:,
      window_size: viewport.values,
    )
  end
when "playwright"
  require "capybara-playwright-driver"

  Capybara.register_driver(:benchmark) do |app|
    Capybara::Playwright::Driver.new(
      app,
      browser_type: :chromium,
      executablePath: chromium,
      headless: true,
      viewport:,
      playwright_cli_executable_path: playwright_cli,
    )
  end
when "selenium"
  require "selenium-webdriver"

  Capybara.register_driver(:benchmark) do |app|
    args = ["--headless"]
    args << "--no-sandbox" if unsandboxed
    options = Selenium::WebDriver::Chrome::Options.new(binary: chromium, args:)
    options.add_emulation(device_metrics: viewport.merge(pixel_ratio: 1, mobile: false))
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

issues = %w[Network Storage Access].flat_map { |area| (1..20).map { |number| "#{area} #{number}" } }
issues_page = File.read(File.join(__dir__, "issues.html"))

app = lambda do |environment|
  request = Rack::Request.new(environment)
  body =
    case request.path_info
    when "/ready"
      "<p>Ready</p>"
    when "/reset-page"
      '<!doctype html><meta name="mini-capybara-reset" content="1">'
    when "/receipt"
      fields = request.params.values_at("name", "color", "newsletter")
      %(<p id="receipt">#{Rack::Utils.escape_html(fields.join(" / "))}</p>)
    when "/issues"
      issues_page
    when "/issues/search"
      query = request.params.fetch("query", "")
      return [200, { "content-type" => "application/json" }, [JSON.generate(issues.grep(/#{Regexp.escape(query)}/i))]]
    when "/issues/save"
      return [200, { "content-type" => "application/json" }, [JSON.generate(request.params.fetch("title"))]]
    else
      form
    end
  [200, { "content-type" => "text/html; charset=utf-8" }, [body]]
end

Capybara.server = :puma, { Silent: true }
Capybara.default_max_wait_time = 5
session = Capybara::Session.new(:benchmark, app)
reset_url = "#{session.server.base_url}/reset-page" if driver == "mini_capybara_driver"
reset_session = -> do
  if reset_url
    unless session.driver.with_page_reuse(reset_url:) { session.reset! }
      raise "Mini Capybara Driver did not reuse the page during reset"
    end
  else
    session.reset!
  end
end

verify_viewport = -> do
  actual = session.evaluate_script("[window.innerWidth, window.innerHeight, window.devicePixelRatio]")
  expected = [*viewport.values, 1]
  raise "Expected viewport #{expected.inspect}, got #{actual.inspect}" unless actual == expected
end

begin
  session.visit("/ready")
  session.assert_text("Ready")
  verify_viewport.call
  ready_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  Integer(iterations).times do
    session.visit("/")
    session.fill_in("Name", with: "Ada Lovelace")
    session.select("Green", from: "Color")
    session.check("Newsletter")
    session.click_button("Save")
    unless session.has_css?("#receipt", exact_text: "Ada Lovelace / Green / yes")
      raise "The form did not submit the expected values"
    end
    reset_session.call
  end
  form_finished_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  Integer(iterations).times do |index|
    session.visit("/issues")
    verify_viewport.call if index.zero?
    session.assert_selector("tbody tr", count: 60)
    session.fill_in("Search issues", with: "Network")
    session.click_button("Search")
    session.assert_selector("tbody tr", count: 20)
    session.find("tbody tr", text: /\ANetwork 4\s+Edit\z/).click_button("Edit")
    session.within("dialog[open]") do
      session.fill_in("Title", with: "Network 4 verified")
      session.click_button("Save")
    end
    session.assert_selector("tbody td", exact_text: "Network 4 verified")
    reset_session.call
  end
  issues_finished_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  puts JSON.generate(
    [
      ready_at - started_at,
      form_finished_at - ready_at,
      issues_finished_at - form_finished_at,
    ],
  )
ensure
  session.quit
end
