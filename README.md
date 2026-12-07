# Mini Capybara Driver

Mini Capybara Driver runs Capybara system tests in Chromium, Edge, Firefox, Safari, and WebKitGTK.

Add `gem "mini_capybara_driver"` to the test group in your Gemfile and run `bundle install`.

## Browser setup

```sh
bundle exec mini_capybara_driver install --with-deps firefox
```

Use the same command with any browser in the table below. On Debian and Ubuntu, `--with-deps` installs the system libraries.

```ruby
require "mini_capybara_driver"

MiniCapybaraDriver.register(:system_browser, browser: :firefox)
Capybara.default_driver = :system_browser
```

Pass `executable:` to use a specific Chromium, Edge, or Firefox binary. Chromium and Firefox cache downloads in `$XDG_CACHE_HOME/mini_capybara_driver` or `~/.cache/mini_capybara_driver`. Set `MINI_CAPYBARA_BROWSER_CACHE` to override that location.

### Chrome Headless Shell

```sh
bundle exec mini_capybara_driver install --with-deps chromium --headless-shell
```

Register the driver with the shell executable.

```ruby
require "mini_capybara_driver"
require "mini_capybara_driver/chromium_installation"

executable = MiniCapybaraDriver::ChromiumInstallation.new(headless_shell: true).path
MiniCapybaraDriver.register(:system_browser, browser: :chromium, executable:)
Capybara.default_driver = :system_browser
```

## Supported browsers

| Browser | Installer platforms |
| --- | --- |
| `:chromium` | macOS and Linux x64 or ARM64 |
| `:edge` | macOS and Debian or Ubuntu x64 |
| `:firefox` | macOS and Linux x64 or ARM64 |
| `:safari` | macOS. Setup enables WebDriver for the Safari supplied by macOS. |
| `:webkit` | Debian or Ubuntu. Setup installs WebKitGTK, MiniBrowser, and Xvfb. |

Set `headless: false` for a visible window. Safari always runs with a visible window. Firefox, Safari, and WebKitGTK also accept an `endpoint:` for an existing browser service.

## License

Copyright 2014 to 2026 Civilized Discourse Construction Kit, Inc. Distributed under the GNU General Public License, version 2 or any later version.
