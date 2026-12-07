# Mini Capybara Driver

Mini Capybara Driver runs Capybara system tests in Chromium, Edge, Firefox, Safari, and WebKitGTK.

Add `gem "mini_capybara_driver"` to the test group in your Gemfile and run `bundle install`.

## Chromium setup

```sh
bundle exec mini_capybara_driver install --with-deps chromium
```

This installs the Chrome for Testing version pinned by the gem. On Debian and Ubuntu, `--with-deps` also installs the system libraries. Add `--headless-shell` to select Chrome Headless Shell. CI images can run `install-deps chromium` separately and cache the browser binaries for the workflow.

```ruby
require "mini_capybara_driver"
require "mini_capybara_driver/chromium_installation"

MiniCapybaraDriver.register(
  :system_browser,
  browser: :chromium,
  executable: MiniCapybaraDriver::ChromiumInstallation.new.path,
)
Capybara.default_driver = :system_browser
```

Pass `executable:` to use a specific browser binary. The installer uses `$XDG_CACHE_HOME/mini_capybara_driver` or `~/.cache/mini_capybara_driver`. Set `MINI_CAPYBARA_BROWSER_CACHE` to override the cache or `MINI_CAPYBARA_BROWSER_IMAGE_CACHE` to locate browsers baked into a CI image.

## Supported browsers

| Browser | Setup |
| --- | --- |
| `:chromium` | Use the installer or pass an executable. |
| `:edge` | Pass the Microsoft Edge executable. |
| `:firefox` | Use the installed Firefox or pass an executable. |
| `:safari` | On macOS, enable remote automation with `safaridriver --enable`. Runs with a visible window. |
| `:webkit` | On Linux, install WebKitWebDriver and MiniBrowser. Install Xvfb for headless runs. |

Set `headless: false` for a visible window. Firefox, Safari, and WebKitGTK also accept an `endpoint:` for an existing browser service.

## License

Copyright 2014 to 2026 Civilized Discourse Construction Kit, Inc. Distributed under the GNU General Public License, version 2 or any later version.
