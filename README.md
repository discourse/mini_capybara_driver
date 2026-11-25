# Mini Capybara Driver

Mini Capybara Driver lets Capybara run system tests against installed browsers. Chromium and Edge use Chrome DevTools Protocol over a pipe. Firefox uses WebDriver BiDi over a WebSocket. Safari and WebKitGTK use their platform WebDriver services.

```ruby
require "mini_capybara_driver"

MiniCapybaraDriver.register(
  :system_browser,
  browser: :chromium,
  executable: "/usr/bin/chromium",
)
Capybara.default_driver = :system_browser
```

| Browser | Mode | Browser options |
| --- | --- | --- |
| `:chromium`, `:edge` | Headless or headed | Pass `executable:` and optional launch `args:`. |
| `:firefox` | Headless or headed | Pass `executable:` to override the launcher or `endpoint:` to use an existing BiDi session. |
| `:safari` | Headed on macOS | Enable remote automation and run `safaridriver --enable`. An optional `download_directory:` enables completed download tracking. |
| `:webkit` | Headless or headed on Linux | Install WebKitGTK with WebKitWebDriver and MiniBrowser. Headless mode starts a private Xvfb display. |

Set `headless: false` for a visible window. Safari and WebKitGTK accept an optional `driver_path:` or WebDriver HTTP `endpoint:`. Use `browser_path:` to select a WebKitGTK MiniBrowser binary.

Capybara handles polling and retries. Applications can supply a JavaScript `settle_script:` function for asynchronous work after input. Chromium, Edge, Safari, and WebKitGTK also accept a `document_ready_script:` expression to check before completing navigation.

## Browser tests

Run `bundle install` and select an installed browser.

```sh
MINI_CAPYBARA_BROWSER=chromium MINI_CAPYBARA_BROWSER_PATH=/usr/bin/chromium \
  bundle exec ruby -Ilib test/browser_test.rb
```

Use `MINI_CAPYBARA_BROWSER_PATH` for Chromium, Edge, Firefox, or MiniBrowser, `MINI_CAPYBARA_DRIVER_PATH` for the classic WebDriver executable, and `MINI_CAPYBARA_ENDPOINT` for a remote endpoint. Set `MINI_CAPYBARA_HEADLESS=0` to run headed. Safari download tests require a dedicated `MINI_CAPYBARA_DOWNLOAD_DIRECTORY` writable by Safari and the test runner.

## Local Discourse integration

The Discourse checkout uses `tmp/mini_capybara_driver` as a Bundler path. With both repositories on the same filesystem, link the gem from the Discourse worktree before running `bundle install`.

```sh
mkdir -p tmp
ln -s /absolute/path/to/mini_capybara_driver tmp/mini_capybara_driver
```

If Discourse runs in a container, make the linked checkout available at the same path inside the container.

## License

Copyright 2014 to 2026 Civilized Discourse Construction Kit, Inc. Distributed under the GNU General Public License, version 2 or any later version.
