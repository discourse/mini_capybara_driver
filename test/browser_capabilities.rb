require "json"
require "timeout"

module BrowserCapabilities
  CDP_BROWSERS = %i[chromium edge].freeze
  DEVTOOLS_BROWSERS = [*CDP_BROWSERS, :firefox].freeze
  private_constant :CDP_BROWSERS, :DEVTOOLS_BROWSERS

  def test_switches_to_an_iframe_and_evaluates_an_async_script
    page.visit("/frame")

    page.within_frame("contract-frame") do
      assert_css "h1", exact_text: "Popup"
      result = page.evaluate_async_script(<<~JS, "frame")
        const [value, done] = arguments;
        setTimeout(() => done({ value, heading: document.querySelector("h1").textContent }), 0);
      JS
      assert_equal({ "value" => "frame", "heading" => "Popup" }, result)
    end

    assert_css "h1", exact_text: "Frame host"
  end

  def test_finds_and_clicks_inside_nested_open_shadow_roots
    only_on(*CDP_BROWSERS)
    page.execute_script(<<~JS)
      document.body.innerHTML = '<div id="host"></div><button>Outside</button>';
      const outer = document.querySelector('#host').attachShadow({ mode: 'open' });
      outer.innerHTML = '<div id="nested"></div>';
      const inner = outer.querySelector('#nested').attachShadow({ mode: 'open' });
      inner.innerHTML = '<form><input name="parentNode"><button type="button">Inside</button></form>';
      inner.querySelector('button').onclick = (event) => event.target.textContent = 'Clicked';
    JS

    page.using_wait_time(0) do
      assert_raises(Capybara::ElementNotFound) { page.find("button").shadow_root }
    end
    outer = page.find("#host").shadow_root
    assert_equal "ShadowRoot", outer.tag_name
    outer.assert_no_selector("button", wait: 0)
    inner = outer.find("#nested").shadow_root
    inner.find("button", text: "Inside").click
    inner.assert_selector("button", text: "Clicked")

    page.execute_script("document.body.insertAdjacentHTML('beforeend', '<form name=host hidden></form>')")
    inner.assert_selector("button", text: "Clicked", wait: 0)

    page.execute_script("document.querySelector('#host').hidden = true")
    inner.assert_no_selector("button", wait: 0)
  end

  def test_waits_for_a_shadow_root_to_attach
    only_on(*CDP_BROWSERS)
    page.execute_script(<<~JS)
      document.body.innerHTML = '<div id="host"></div>';
      const host = document.querySelector("#host");
      setTimeout(() => { host.attachShadow({ mode: "open" }).innerHTML = "<span>Ready</span>"; }, 100);
    JS

    page.find("#host").shadow_root.assert_selector("span", text: "Ready")
  end

  def test_clicks_iframe_content_from_the_parent_at_the_center_and_an_offset
    only_on(*CDP_BROWSERS)
    page.visit("/frame")
    page.execute_script(<<~JS)
      document.querySelector("#contract-frame").style.cssText =
        "width: 200px; height: 100px; border: 0";
    JS
    page.within_frame("contract-frame") do
      page.execute_script(<<~JS)
        window.contractClicks = [];
        document.addEventListener("click", event => {
          window.contractClicks.push([event.clientX, event.clientY, event.isTrusted]);
        });
      JS
    end

    with_browser do |browser|
      frame = browser.locator("#contract-frame")
      frame.click
      frame.click(position: { x: 20, y: 30 })
    end

    page.within_frame("contract-frame") do
      assert_equal [[100, 50, true], [20, 30, true]], page.evaluate_script("window.contractClicks")
    end
  end

  def test_rejects_a_click_on_a_covered_iframe
    only_on(*CDP_BROWSERS)
    page.visit("/frame")
    page.execute_script(<<~JS)
      const overlay = document.createElement("button");
      overlay.style.cssText = "position: fixed; inset: 0; z-index: 1";
      overlay.addEventListener("click", () => { window.contractOverlayClicked = true; });
      document.body.append(overlay);
    JS

    error = assert_raises(MiniCapybaraDriver::CDPDriver::InteractionError) do
      page.find("#contract-frame").click(wait: 0)
    end
    assert_match(/NativeElementCovered/, error.message)
    assert_nil page.evaluate_script("window.contractOverlayClicked ?? null")
  end

  def test_holds_the_mouse_button_for_the_requested_click_delay
    only_on(*CDP_BROWSERS)
    page.execute_script(<<~JS)
      document.body.innerHTML = '<button>Delayed click</button>';
      window.contractClickEvents = [];
      const button = document.querySelector("button");
      for (const type of ["mousedown", "mouseup", "click"]) {
        button.addEventListener(type, event => {
          window.contractClickEvents.push([event.type, event.isTrusted, event.timeStamp]);
        });
      }
    JS

    page.find_button("Delayed click").click(delay: 0.15)

    events = page.evaluate_script("window.contractClickEvents")
    assert_equal [["mousedown", true], ["mouseup", true], ["click", true]], events.map { |event| event.first(2) }
    assert_operator events[1].last - events[0].last, :>=, 140
  end

  def test_preserves_selector_cardinality_and_script_receivers
    only_on(*CDP_BROWSERS)
    page.visit("/frame")

    assert_empty page.all("h2", wait: 0)
    assert_equal ["Frame host"], page.all("h1").map(&:text)
    page.within_frame("contract-frame") do
      headline = page.find("h1")
      assert_equal ["Popup"], page.all(:xpath, "//h1").map(&:text)
      result = page.evaluate_script("[this === globalThis, arguments[0].textContent, arguments[1]]", headline, "iframe")
      assert_equal [true, "Popup", "iframe"], result
    end

    page.visit("/")
    assert_equal ["Save profile", "Upload"], page.all("form button").map(&:text)
    assert_equal ["Save profile", "Upload"], page.find("body").all(:xpath, ".//form//button").map(&:text)
  end

  def test_traverses_browser_history
    page.visit("/compose")
    page.visit("/popup")

    3.times do
      page.go_back
      assert_current_path "/compose"

      page.go_forward
      assert_current_path "/popup"
    end
  end

  def test_matches_text_in_an_ancestor_selector_and_reports_locator_visibility
    page.execute_script(<<~JS)
      document.body.innerHTML = `
        <main>
          <section><span>Release notes</span><button>Read</button></section>
          <section><span>Other</span><button hidden>Hide</button></section>
        </main>
      `;
    JS

    assert_equal "Read", page.find("section:has-text('release notes') > button").text
    with_browser do |browser|
      sections = browser.locator("main")
      assert sections.locator("section", hasText: "Release notes").locator("button").visible?
      assert sections.locator("section", hasText: "Other").locator("button").hidden?
      assert sections.locator("section", hasText: "Missing").hidden?
    end
  end

  def test_hovers_at_the_same_coordinates_after_navigation
    2.times do |navigation|
      page.visit("/?hover=#{navigation}")
      page.execute_script(<<~JS)
        document.body.innerHTML = '<button style="position:fixed;left:100px;top:100px">Hover target</button>';
        const button = document.querySelector("button");
        button.addEventListener("pointerover", (event) => {
          button.dataset.trustedHover = event.isTrusted;
        });
      JS

      page.find_button("Hover target").hover

      assert_css "button[data-trusted-hover='true']"
    end
  end

  def test_evaluates_signed_zero_inside_an_array
    assert_equal [0, 0, -2], page.evaluate_script("[-0, 0, -2]")
  end

  def test_reset_clears_indexed_db_cache_and_navigation_state
    only_on(*CDP_BROWSERS)
    initial_history = page.evaluate_script("history.length")
    page.visit("/popup")
    assert_operator page.evaluate_script("history.length"), :>, initial_history
    assert_equal true, page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      window.name = "contract";
      const database = new Promise((resolve, reject) => {
        const request = indexedDB.open("contract");
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
      });
      Promise.all([caches.open("contract"), database]).then(([, db]) => {
        window.contractDatabase = db;
        done(true);
      }, (error) => done(String(error)));
    JS

    page.reset!
    page.visit("/")

    assert_equal [initial_history, ""], page.evaluate_script("[history.length, window.name]")
    assert_equal [false, false], page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      Promise.all([
        caches.has("contract"),
        indexedDB.databases().then((databases) => databases.some(({name}) => name === "contract"))
      ]).then(done, (error) => done(String(error)));
    JS
  end

  def test_fills_the_original_input_when_a_listener_changes_focus
    page.execute_script(<<~JS)
      document.body.innerHTML = '<input id="source"><input id="sink">';
      document.querySelector("#source").addEventListener("input", () => {
        document.querySelector("#sink").focus();
      }, { once: true });
    JS

    page.fill_in("source", with: "This is a test message!")

    assert_includes page.find_field("source").value, "!"
    assert_field "sink", with: ""
  end

  def test_reports_console_messages_and_uncaught_errors
    messages = Queue.new
    errors = Queue.new
    with_browser do |browser|
      browser.on("console", ->(message) { messages << message.text if message.text == "contract warning" })
      browser.on("pageerror", ->(error) { errors << error.message if error.message.include?("contract error") })
      page.evaluate_async_script(<<~JS)
        const done = arguments[0];
        console.warn("contract warning");
        setTimeout(() => { throw new Error("contract error"); }, 0);
        setTimeout(done, 50);
      JS
      browser.drain_browser_logs if browser.respond_to?(:drain_browser_logs)
    end

    assert_equal "contract warning", messages.pop(timeout: 5)
    assert_includes errors.pop(timeout: 5).to_s, "contract error"
  end

  def test_adds_and_reads_an_http_only_cookie
    with_browser do |browser|
      browser.add_cookies([{ name: "contract", value: "secret", url: page.current_url, httpOnly: true }])

      assert_equal "secret", browser.cookies.find { |cookie| cookie["name"] == "contract" }&.fetch("value")
    end
    refute_includes page.evaluate_script("document.cookie"), "contract="
    page.visit("/cookie")
    assert_text "Cookie seen: secret"
  end

  def test_preloads_a_script_before_the_document_runs_and_reports_its_diagnostics
    only_on(*DEVTOOLS_BROWSERS)
    messages = Queue.new
    with_browser do |browser|
      browser.on("console", ->(message) { messages << message.text if message.text == "contract preload" })
      browser.add_init_script(script: 'window.contractPreload = "Preloaded"; console.warn("contract preload")')
    end

    page.visit("/preload")
    assert_css "#preload", exact_text: "Preloaded"
    assert_equal "contract preload", messages.pop(timeout: 5)

    page.reset!
    page.visit("/preload")
    assert_css "#preload", exact_text: "Missing preload"
  end

  def test_runs_the_launch_preload_in_driver_opened_pages_and_frames
    only_on(*CDP_BROWSERS)
    preloaded = Capybara::Session.new(:preloaded_browser_contract, page.app)

    preloaded.visit("/preload")
    assert_css preloaded, "#preload", exact_text: "Preloaded"
    result = preloaded.evaluate_async_script(<<~JS)
      const done = arguments[0];
      navigator.serviceWorker.register("/missing-worker.js").then(() => done("Blocked"), error => done(error.message));
    JS
    assert_equal "Blocked", result

    preloaded.within_window(preloaded.open_new_window) do
      preloaded.visit("/preload-frame")
      preloaded.within_frame("preload-frame") do
        assert_css preloaded, "#preload", exact_text: "Preloaded"
      end
    end
  ensure
    preloaded&.quit
  end

  def test_reports_requests_and_navigation_response_status
    only_on(*DEVTOOLS_BROWSERS)
    requests = Queue.new
    with_browser do |browser|
      browser.on("request", ->(request) { requests << request.url if request.url.end_with?("/status") })
    end

    page.visit("/status")

    assert_text "Contract unavailable"
    assert_equal 503, page.status_code
    assert_equal page.current_url, requests.pop(timeout: 5)
  end

  def test_emulates_offline_requests_and_reconnects
    only_on(*DEVTOOLS_BROWSERS)
    fetch = <<~JS
      const done = arguments[0];
      fetch("/route-probe", { cache: "no-store" }).then(response => response.text()).then(done, () => done("offline"));
    JS

    with_browser do |browser|
      browser.set_offline(offline: true)
      assert_equal "offline", page.evaluate_async_script(fetch)
    ensure
      browser.set_offline(offline: false)
    end

    assert_includes page.evaluate_async_script(fetch), "Response from the Rack app"
  end

  def test_overrides_the_clock_and_timezone_until_reset
    only_on(*DEVTOOLS_BROWSERS)

    with_browser do |browser|
      browser.clock.install(time: Time.utc(2000, 1, 1))
      browser.clock.fast_forward(10_000)
      browser.override_timezone("Pacific/Honolulu")
    end

    assert_in_delta 946_684_810_000, page.evaluate_script("Date.now()"), 5_000
    assert_equal "Pacific/Honolulu", page.evaluate_script("Intl.DateTimeFormat().resolvedOptions().timeZone")

    page.reset!
    page.visit("/")
    assert_in_delta Time.now.to_i * 1000, page.evaluate_script("Date.now()"), 5_000
  end

  def test_emulates_the_preferred_color_scheme
    only_on(*DEVTOOLS_BROWSERS)
    if browser_name == :firefox && firefox_major_version < 159
      skip "Color scheme emulation requires Firefox 159 or newer"
    end

    with_browser { |browser| browser.emulate_media(colorScheme: "dark") }

    assert page.evaluate_script('matchMedia("(prefers-color-scheme: dark)").matches')
  end

  def test_isolates_simultaneous_browser_sessions
    only_on(*DEVTOOLS_BROWSERS, :webkit)
    skip "A remote WebKitWebDriver serves one session at a time" if browser_name == :webkit && ENV["MINI_CAPYBARA_ENDPOINT"]

    second = Capybara::Session.new(:browser_contract, page.app)
    page.execute_script('localStorage.setItem("contract", "first")')

    second.visit(page.current_url)

    assert_nil second.evaluate_script('localStorage.getItem("contract")')
    assert_equal "first", page.evaluate_script('localStorage.getItem("contract")')
  ensure
    second&.quit
  end

  def test_recovers_from_a_browser_exit_on_reset
    only_on(*CDP_BROWSERS)
    recovery = Capybara::Session.new(:browser_contract, page.app)
    recovery.visit("/")
    previous_window = recovery.current_window
    retained_upload = recovery.driver.retain_uploads([__FILE__]).fetch(0)
    recovery.execute_script('localStorage.setItem("contract", "before exit")')

    recovery.driver.with_browser_page do |browser|
      assert_raises(IOError) do
        Timeout.timeout(5) do
          browser.command("Browser.close", browser: true)
          loop do
            browser.command("Browser.getVersion", browser: true)
            sleep 0.01
          end
        end
      end
    end

    recovery.reset!
    refute File.exist?(retained_upload)
    recovery.visit("/")

    assert previous_window.closed?
    assert_equal 1, recovery.windows.size
    assert_nil recovery.evaluate_script('localStorage.getItem("contract")')
  ensure
    recovery&.quit
  end

  def test_grants_browser_permissions_until_reset
    only_on(*CDP_BROWSERS)
    read_permission = <<~JS
      navigator.permissions.query({ name: "geolocation" }).then(state => arguments[0](state.state));
    JS
    previous = page.evaluate_async_script(read_permission)
    with_browser { |browser| browser.grant_permissions(["geolocation"], origin: page.current_url) }
    assert_equal "granted", page.evaluate_async_script(read_permission)

    page.reset!
    page.visit("/")

    assert_equal previous, page.evaluate_async_script(read_permission)
  end

  def test_transfers_text_and_html_through_the_clipboard
    prepare_clipboard
    result = clipboard_script(<<~JS)
      const done = arguments[0];
      const item = new ClipboardItem({
        "text/plain": new Blob(["contract text"], { type: "text/plain" }),
        "text/html": new Blob(["<b>contract text</b>"], { type: "text/html" })
      });
      navigator.clipboard.write([item])
        .then(() => navigator.clipboard.read())
        .then(async ([entry]) => {
          const text = await (await entry.getType("text/plain")).text();
          const html = document.createElement("template");
          html.innerHTML = await (await entry.getType("text/html")).text();
          done([text, html.content.querySelector("b")?.textContent]);
        }).catch(error => done(error.message));
    JS

    assert_equal ["contract text", "contract text"], result
  end

  def test_transfers_a_png_through_the_clipboard
    prepare_clipboard
    if browser_name == :firefox && firefox_major_version < 158
      skip "Firefox 158 introduced native image clipboard support in headless mode"
    end
    result = clipboard_script(<<~JS)
      const done = arguments[0];
      const canvas = document.createElement("canvas");
      canvas.width = canvas.height = 2;
      canvas.getContext("2d").fillRect(0, 0, 2, 2);
      const image = new Promise(resolve => canvas.toBlob(resolve, "image/png"));
      navigator.clipboard.write([new ClipboardItem({ "image/png": image })])
        .then(() => navigator.clipboard.read())
        .then(([item]) => item.getType("image/png"))
        .then(blob => done(blob.size), error => done(error.message));
    JS

    assert_kind_of Integer, result
    assert_operator result, :>, 8
  end

  def test_drags_and_drops_native_html_data
    only_on(*CDP_BROWSERS)
    page.visit("/drag")

    with_browser { |browser| browser.drag_and_drop("#drag-source", "#drop-target") }

    assert_css "#drop-target", exact_text: "Dropped browser contract"
  end

  def test_creates_a_real_credential_with_a_virtual_authenticator
    only_on(*CDP_BROWSERS)
    url = URI(page.current_url)
    url.host = "localhost"
    page.visit(url.to_s)
    with_browser do |browser|
      session = browser.context.new_cdp_session(browser)
      session.send_message("WebAuthn.enable")
      session.send_message("WebAuthn.addVirtualAuthenticator", params: {
        options: {
          protocol: "ctap2",
          transport: "usb",
          automaticPresenceSimulation: true,
        },
      })

      result = page.evaluate_async_script(<<~JS)
        const done = arguments[0];
        const publicKey = {
          challenge: Uint8Array.of(1, 2, 3, 4),
          rp: { name: "Browser contract" },
          user: { id: Uint8Array.of(1), name: "test", displayName: "Test" },
          pubKeyCredParams: [{ type: "public-key", alg: -7 }],
          authenticatorSelection: { userVerification: "discouraged" }
        };
        navigator.credentials.create({ publicKey })
          .then(credential => done(credential.type), error => done(error.message));
      JS

      assert_equal "public-key", result
    ensure
      session&.send_message("WebAuthn.disable")
    end
  end

  def test_reports_dialogs
    page.visit("/dialog")

    if DEVTOOLS_BROWSERS.include?(browser_name)
      dialogs = Queue.new
      with_browser { |browser| browser.on("dialog", ->(dialog) { dialogs << dialog.fetch("message") }) }
      page.click_button("Open alert")
      assert_equal "Browser contract alert", dialogs.pop(timeout: 5)
    else
      assert_equal "Browser contract alert", page.accept_alert("Browser contract alert") { page.click_button("Open alert") }
    end
  end

  def test_emulates_touch_input_on_mobile
    only_on(*DEVTOOLS_BROWSERS)
    mobile = Capybara::Session.new(:mobile_browser_contract, page.app)
    url = URI(page.current_url)
    url.path = "/touch"
    mobile.visit(url.to_s)

    mobile.driver.with_browser_page { |browser| browser.touchscreen.tap_point(40, 40) }

    assert_equal "Trusted touch", mobile.find("#touch-result").text
    if browser_name == :firefox
      assert_equal 390, mobile.evaluate_script("innerWidth")
    else
      assert_equal [414, 736, 2], mobile.evaluate_script("[innerWidth, innerHeight, devicePixelRatio]")
    end
  ensure
    mobile&.quit
  end

  def test_waits_for_the_application_readiness_script_before_returning_from_navigation
    page.visit("/readiness")

    assert_equal "Ready", page.evaluate_script('document.querySelector("#ready-result").textContent')
  end

  def test_waits_for_a_pending_request_after_click
    page.visit("/hooks?action=click")

    page.click_button("Update status")

    assert_settled_request
  end

  def test_waits_for_a_pending_request_after_scrolling
    page.visit("/hooks?action=scroll")

    page.find("#settle-scroll").scroll_to(:bottom)

    assert_settled_request
  end

  def test_waits_for_a_pending_request_after_resizing
    page.visit("/hooks?action=resize")
    width, height = page.current_window.size

    page.current_window.resize_to(width - 200, height - 200)

    assert_settled_request
  end

  def test_waits_for_a_pending_request_after_unselecting_an_option
    page.visit("/hooks?action=change")

    page.unselect("Selected option", from: "Options")

    assert_settled_request
  end

  def test_writes_a_chromium_trace
    only_on(*CDP_BROWSERS)
    Dir.mktmpdir do |directory|
      path = File.join(directory, "trace.json")

      with_browser do |browser|
        browser.start_trace
        page.evaluate_script('performance.mark("browser-contract")')
        browser.stop_trace(path)
      end

      events = JSON.parse(File.read(path)).fetch("traceEvents")
      assert events.any? { |event| event["name"] == "browser-contract" }
    end
  end

  def test_records_a_chromium_video
    only_on(*CDP_BROWSERS)
    Dir.mktmpdir do |directory|
      path = File.join(directory, "recording.webm")
      with_browser do |browser|
        browser.start_video
        page.evaluate_async_script(<<~JS)
          const done = arguments[0];
          document.querySelector("h1").animate(
            [{ transform: "translateX(0px)" }, { transform: "translateX(180px)" }],
            { duration: 600 }
          ).finished.then(() => done());
        JS
        browser.stop_video(path)
      end

      assert_equal "\x1a\x45\xdf\xa3".b, File.binread(path, 4)
    end
  end

  private

  def assert_settled_request
    assert_equal "Settled", page.evaluate_script('document.querySelector("#settle-result").textContent')
  end

  def browser_name
    self.class.const_get(:BROWSER)
  end

  def firefox_major_version
    page.evaluate_script("navigator.userAgent")[/Firefox\/(\d+)/, 1].to_i
  end

  def only_on(*browsers)
    skip "This capability is available on #{browsers.join(", ")}" unless browsers.include?(browser_name)
  end

  def with_browser(&block)
    page.driver.with_browser_page(&block)
  end

  def prepare_clipboard
    only_on(*DEVTOOLS_BROWSERS)
    if browser_name == :firefox && (ENV["MINI_CAPYBARA_HEADLESS"] == "0" || ENV["MINI_CAPYBARA_ENDPOINT"])
      skip "Firefox clipboard requires a locally launched headless browser"
    end
    with_browser do |browser|
      if browser.respond_to?(:prepare_clipboard)
        browser.prepare_clipboard
      else
        browser.grant_permissions(%w[clipboard-read clipboard-write], origin: page.current_url)
      end
    end
  end

  def clipboard_script(script)
    if page.driver.respond_to?(:evaluate_clipboard)
      page.driver.evaluate_clipboard(script)
    else
      page.evaluate_async_script(script)
    end
  end
end
