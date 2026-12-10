require "minitest/autorun"
require "tmpdir"
require "uri"
require "mini_capybara_driver"
require "capybara/minitest"
require_relative "browser_contract_app"
require_relative "browser_capabilities"

class BrowserTest < Minitest::Test
  include Capybara::Minitest::Assertions
  include BrowserCapabilities

  Capybara.server = :puma, { Silent: true }
  Capybara.default_max_wait_time = 5

  arguments = ARGV.shift(ARGV.take_while { |argument| !argument.start_with?("-") }.length)
  browser, mode = arguments
  BROWSER = (browser || "chromium").to_sym
  MODE = mode || (BROWSER == :safari ? "headed" : "headless")
  DOWNLOAD_DIRECTORY = ENV["MINI_CAPYBARA_DOWNLOAD_DIRECTORY"]
  private_constant :BROWSER, :MODE, :DOWNLOAD_DIRECTORY
  unless arguments.length <= 2 && %w[headed headless headless-shell].include?(MODE)
    abort "Usage: ruby test/browser_test.rb [browser [headed|headless|headless-shell]] [Minitest options]"
  end
  abort "Headless Shell requires Chromium" if MODE == "headless-shell" && BROWSER != :chromium

  executable = ENV["MINI_CAPYBARA_BROWSER_PATH"]
  headless = MODE == "headless-shell" ? :shell : MODE != "headed"

  options = {
    browser: BROWSER,
    headless:,
    driver_path: ENV["MINI_CAPYBARA_DRIVER_PATH"],
    endpoint: ENV["MINI_CAPYBARA_ENDPOINT"],
    download_directory: DOWNLOAD_DIRECTORY,
    settle_script: "() => window.contractSettle?.()",
    document_ready_script: "!window.contractReadinessPending",
  }
  binary_option = BROWSER == :webkit ? :browser_path : :executable
  options[binary_option] = executable
  MiniCapybaraDriver.register(:browser_contract, **options.compact)
  if %i[chromium edge firefox].include?(BROWSER)
    mobile_options = BROWSER == :firefox ? {} : { viewport: { width: 414, height: 736 }, device_scale_factor: 2 }
    MiniCapybaraDriver.register(:mobile_browser_contract, **options.compact, **mobile_options, mobile: true)
  end
  if %i[chromium edge].include?(BROWSER)
    MiniCapybaraDriver.register(
      :preloaded_browser_contract,
      **options.compact,
      preload_script: 'window.contractPreload = "Preloaded";',
      block_service_workers: true,
    )
  end
  if BROWSER == :chromium
    reuse_options = MODE == "headless-shell" ? {} : { reuse_page: true }
    MiniCapybaraDriver.register(
      :reusable_browser_contract,
      **options.compact,
      **reuse_options,
      block_service_workers: true,
    )
  end
  if MODE == "headless-shell"
    MiniCapybaraDriver.register(
      :unthrottled_browser_contract,
      **options.compact,
      args: %w[--disable-gpu-vsync --disable-frame-rate-limit],
    )
  end

  def self.browser_session
    @page ||= Capybara::Session.new(:browser_contract, BrowserContractApp.new)
  end

  Minitest.after_run { @page&.quit }

  def setup
    @page = self.class.browser_session
    page.visit("/")
  end

  def teardown
    page&.reset!
  end

  def test_click_finishes_before_a_frame_scheduled_by_pointer_down
    skip "Requires unthrottled Chromium frames" unless MODE == "headless-shell"

    session = Capybara::Session.new(:unthrottled_browser_contract, BrowserContractApp.new)
    session.visit("/")
    session.execute_script(<<~JS)
      const button = document.createElement("button");
      button.textContent = "Move me";
      button.style.cssText = "position: fixed; top: 100px; left: 48px";
      button.addEventListener("pointerdown", () => {
        requestAnimationFrame(() => { button.style.left = "288px"; });
      });
      button.addEventListener("click", () => { button.textContent = "Activated"; });
      document.body.append(button);
    JS

    session.click_button("Move me")

    session.assert_selector(:button, "Activated")
  ensure
    session&.quit
  end

  def test_finds_visible_elements_and_submits_a_form
    assert_title "Browser contract"
    assert_css "h1", text: "Browser contract"
    refute_css "p", text: "Hidden note"
    assert_css "p", text: "Hidden note", visible: :all

    page.within(:xpath, "//form[@id='profile']") do
      page.fill_in("Name", with: "Ada")
      page.check("Send updates")
      page.select("Blue", from: "Color")
      page.click_button("Save profile")
    end

    assert_current_path "/profile"
    assert_text "Ada / yes / blue"
  end

  def test_dispatches_trusted_keys_and_click_after_navigation
    page.click_link("Compose")
    assert_current_path "/compose"

    message = page.find_field("Message")
    message.send_keys("two + two", %i[shift left], "3")
    message.send_keys(:left, :shift, "a")
    page.click_button("Send")

    assert_css "#receipt", exact_text: "two + twA3 | key=true | click=true"
  end

  def test_visits_a_fragment_and_refreshes_the_document
    page.execute_script("document.querySelector('#contract').textContent = 'Changed heading'")

    page.visit("/#contract")

    assert_equal "#contract", page.evaluate_script("location.hash")
    assert_css "#contract", exact_text: "Changed heading"

    page.refresh

    assert_css "#contract", exact_text: "Browser contract"
  end

  def test_follows_an_http_redirect
    page.visit("/http-redirect")

    assert_current_path "/compose"
    assert_css "h1", exact_text: "Compose"
  end

  def test_follows_a_client_redirect
    page.visit("/client-redirect")

    assert_current_path "/popup"
    assert_css "h1", exact_text: "Popup"
  end

  def test_waits_for_the_destination_when_app_settlement_redirects
    skip "Requires CDP navigation" unless CDP_BROWSERS.include?(BROWSER)

    page.visit("/settlement-redirect")

    assert_equal "/readiness", page.evaluate_script("location.pathname")
    assert_equal false, page.evaluate_script("window.contractReadinessPending")
  end

  def test_reports_application_readiness_errors
    skip "Requires CDP navigation" unless CDP_BROWSERS.include?(BROWSER)

    error = assert_raises(RuntimeError) { page.visit("/readiness-error") }

    assert_match "Cannot find context in the application", error.message
  end

  def test_uploads_a_file_with_a_form
    Dir.mktmpdir do |directory|
      path = File.join(directory, "notes.txt")
      File.write(path, "Meeting notes")

      page.attach_file("Attachment", path)
    end

    page.click_button("Upload")

    assert_current_path "/upload"
    assert_text "notes.txt: Meeting notes"
  end

  def test_opens_a_tab_and_switches_back
    original = page.current_window
    tab = page.open_new_window

    page.within_window(tab) do
      page.visit("/popup")
      assert_current_path "/popup"
      assert_css "h1", text: "Popup"
    end

    assert_equal original, page.current_window
    tab.close
    assert tab.closed?
  end

  def test_switches_to_a_popup_after_its_first_navigation_commits
    skip "Requires CDP navigation" unless CDP_BROWSERS.include?(BROWSER)

    destination = URI.join(page.current_url, "/slow-popup?report=42").to_s
    popup = page.window_opened_by do
      page.execute_script("window.open('/slow-popup?report=42', '_blank', 'noopener')")
    end

    page.within_window(popup) { assert_equal destination, page.current_url }
  end

  def test_switches_to_an_intentionally_blank_popup
    skip "Requires CDP navigation" unless CDP_BROWSERS.include?(BROWSER)

    popup = page.window_opened_by { page.execute_script("window.open('about:blank')") }

    page.within_window(popup) { assert_equal "about:blank", page.current_url }
  end

  def test_switches_to_a_popup_when_navigation_ends_without_committing
    skip "Requires CDP navigation" unless CDP_BROWSERS.include?(BROWSER)

    popup = page.window_opened_by do
      page.execute_script("window.open('/slow-popup?no-content=1', '_blank', 'noopener')")
    end

    page.within_window(popup) { assert_equal "about:blank", page.current_url }
  end

  def test_reset_clears_cookies_storage_and_extra_windows
    write_state = <<~JS
      localStorage.setItem("contract", "present");
      sessionStorage.setItem("contract", "present");
      document.cookie = "contract=present; path=/";
    JS
    read_state = <<~JS
      [
        localStorage.getItem("contract"),
        sessionStorage.getItem("contract"),
        document.cookie.includes("contract=present")
      ]
    JS
    stored_state = ["present", "present", true]
    empty_state = [nil, nil, false]
    paths_to_check = ["/"]

    original = page.current_window
    page.execute_script(write_state)
    assert_equal stored_state, page.evaluate_script(read_state)
    popup = page.window_opened_by { page.click_link("Open popup") }
    assert_equal 2, page.windows.size

    if CDP_BROWSERS.include?(BROWSER)
      second_origin = URI(page.current_url)
      second_origin.host = second_origin.host == "localhost" ? "127.0.0.1" : "localhost"
      paths_to_check << second_origin.to_s
      page.within_window(popup) do
        page.visit(second_origin.to_s)
        assert_equal empty_state, page.evaluate_script(read_state)
        page.execute_script(write_state)
        assert_equal stored_state, page.evaluate_script(read_state)
      end
    end

    page.reset!

    assert_equal 1, page.windows.size
    assert original.closed?
    assert popup.closed?
    paths_to_check.each do |path|
      page.visit(path)
      assert_equal empty_state, page.evaluate_script(read_state)
    end
  end

  def test_reuses_a_clean_tab_and_clears_document_and_browsing_state
    skip "Requires Chromium page reuse" unless BROWSER == :chromium

    session = Capybara::Session.new(:reusable_browser_contract, BrowserContractApp.new)
    session.visit("/")
    session.reset!
    session.visit("/")
    window = session.current_window
    reset_url = "#{session.server.base_url}/reset-page"
    session.visit("/popup")

    4.times do
      session.execute_script(<<~JS)
        sessionStorage.setItem("example", "session");
        localStorage.setItem("example", "local");
        document.cookie = "example=cookie; path=/";
        window.name = "example";
        window.exampleState = true;
      JS
      assert session.driver.with_page_reuse(reset_url:) { session.reset! }
      assert_equal window, session.current_window
      assert_equal reset_url, session.current_url
      assert_nil session.evaluate_script("window.exampleState")
      assert_equal "", session.evaluate_script("window.name")
      assert_equal [nil, nil, ""], session.evaluate_script(
        '[sessionStorage.getItem("example"), localStorage.getItem("example"), document.cookie]',
      )
      session.go_back
      assert_equal reset_url, session.current_url
    end

    session.reset!
    assert window.closed?
  ensure
    session&.quit
  end

  def test_replaces_the_tab_after_a_cross_origin_round_trip
    skip "Requires Chromium page reuse" unless BROWSER == :chromium

    session = Capybara::Session.new(:reusable_browser_contract, BrowserContractApp.new)
    session.visit("/")
    session.reset!
    session.visit("/")
    window = session.current_window
    reset_url = "#{session.server.base_url}/reset-page"
    second_origin = URI(session.current_url)
    second_origin.host = second_origin.host == "localhost" ? "127.0.0.1" : "localhost"
    session.visit(second_origin.to_s)
    session.execute_script(<<~JS)
      sessionStorage.setItem("example", "other origin");
      localStorage.setItem("example", "other origin");
      document.cookie = "example=other-origin; path=/";
    JS
    session.visit("/")

    refute session.driver.with_page_reuse(reset_url:) { session.reset! }
    assert window.closed?
    session.visit(second_origin.to_s)
    assert_equal [nil, nil, ""], session.evaluate_script(
      '[sessionStorage.getItem("example"), localStorage.getItem("example"), document.cookie]',
    )
  ensure
    session&.quit
  end

  def test_replaces_the_tab_when_garbage_collection_fails_during_reuse
    skip "Requires Chromium page reuse" unless BROWSER == :chromium

    session = Capybara::Session.new(:reusable_browser_contract, BrowserContractApp.new)
    session.visit("/")
    session.reset!
    session.visit("/")
    driver = session.driver
    window = session.current_window
    reset_url = "#{session.server.base_url}/reset-page"
    original_command = driver.method(:command)
    driver.define_singleton_method(:command) do |method, *args, **options|
      raise "HeapProfiler.collectGarbage: collection failed" if method == "HeapProfiler.collectGarbage"

      original_command.call(method, *args, **options)
    end

    2.times do
      assert driver.with_page_reuse(reset_url:) { session.reset! }
      session.visit("/")
    end

    refute driver.with_page_reuse(reset_url:) { session.reset! }
    assert window.closed?
    session.visit("/")
    assert session.has_css?("h1", text: "Browser contract")
  ensure
    session&.quit
  end

  def test_saves_a_png_screenshot
    Dir.mktmpdir do |directory|
      path = page.save_screenshot(File.join(directory, "page.png"))
      signature, width_px, height_px = File.binread(path, 24).unpack("a8x8NN")

      assert_equal "\x89PNG\r\n\x1a\n".b, signature
      assert_operator width_px, :>, 0
      assert_operator height_px, :>, 0
    end
  end

  def test_downloads_a_file_and_removes_it_on_reset
    skip "WebKitGTK does not report completed downloads" if BROWSER == :webkit
    if BROWSER == :safari && DOWNLOAD_DIRECTORY.to_s.empty?
      skip "Safari downloads require MINI_CAPYBARA_DOWNLOAD_DIRECTORY"
    end

    download = page.driver.with_browser_page do |browser|
      browser.expect_download { page.click_link("Download notes") }
    end
    path = download.path
    assert_equal "Notes from the browser contract", File.read(path)

    page.reset!

    refute File.exist?(path)
  end

  def test_intercepts_a_request_until_reset
    skip "Classic WebDriver does not support network interception" if %i[safari webkit].include?(BROWSER)

    handler = ->(route, _request) do
      route.fulfill(status: 200, headers: { "content-type" => "text/html" }, body: "Intercepted response")
    end
    page.driver.with_browser_page { |browser| browser.route(%r{/route-probe\z}, handler) }
    page.visit("/route-probe")
    assert_text "Intercepted response"

    page.reset!
    page.visit("/route-probe")

    assert_text "Response from the Rack app"
  end

  def test_reads_the_body_of_an_intercepted_post
    skip "Requires a CDP browser" unless CDP_BROWSERS.include?(BROWSER)

    handler = ->(route, request) do
      route.fulfill(contentType: "application/json", body: request.post_data)
    end
    page.driver.with_browser_page { |browser| browser.route(%r{/route-probe\z}, handler) }
    payload = { "name" => "Café" }

    response = page.evaluate_async_script(<<~JS, payload)
      const [payload, done] = arguments;
      fetch("/route-probe", { method: "POST", body: JSON.stringify(payload) })
        .then(response => response.json())
        .then(done, error => done({ error: String(error) }));
    JS

    assert_equal payload, response
  end

  def test_continues_a_cancelled_request_without_reporting_a_routing_error
    only_on(*CDP_BROWSERS)

    paused = Queue.new
    resume = Queue.new
    handler = ->(route, _request) do
      paused << true
      resume.pop
      route.continue
    end

    with_browser do |browser|
      browser.wait_for_load_state(state: "networkidle", timeout: 5000)
      browser.route(%r{/route-probe\z}, handler, times: 1)
    end
    page.execute_script(<<~JS)
      window.routeController = new AbortController();
      window.routeResult = fetch("/route-probe", { signal: routeController.signal })
        .then(() => "completed", error => error.name);
    JS
    assert paused.pop(timeout: 5), "Expected the request to pause"
    assert_equal "AbortError", page.evaluate_async_script(<<~JS)
      routeController.abort();
      routeResult.then(arguments[0]);
    JS
    with_browser { |browser| browser.wait_for_load_state(state: "networkidle", timeout: 5000) }

    resume << true
    page.reset!
    page.visit("/route-probe")
    assert_text "Response from the Rack app"
  ensure
    resume&.close
  end

  private

  attr_reader :page
end
