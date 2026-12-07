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

## Capybara benchmark

Each sample starts a Ruby process and a browser, submits and checks a local form 50 times, resets the Capybara session after each submission, and exits. All drivers use the same headless Chrome for Testing binary. Mini Capybara Driver uses page reuse, as configured in Discourse.

Medians of three serial runs on a Mac Studio (M4 Max, macOS 26.6.2), with Ruby 3.4.9 and Chrome for Testing 156.0.8078.4. CPU time is user plus system time. Max RSS is the peak reported by `/usr/bin/time` for a single process.

| Driver | Wall time (s) | CPU time (s) | Max RSS (MiB) |
| --- | ---: | ---: | ---: |
| Mini Capybara Driver 0.1.0 | 9.50 | 9.12 | 213.3 |
| Selenium 4.54.0 | 7.02 | 6.16 | 232.5 |
| Playwright adapter 0.5.15 | 12.99 | 25.57 | 216.0 |
| Cuprite 1.0 | 17.92 | 21.78 | 216.3 |

Run from a repository checkout on macOS or Linux with Node.js, npm, and `/usr/bin/time` available.

```sh
BUNDLE_GEMFILE=benchmark/Gemfile bundle install
BUNDLE_GEMFILE=benchmark/Gemfile bundle exec ruby benchmark/run.rb
```

On Debian or Ubuntu, `/usr/bin/time` comes from the `time` package. Use `BUNDLE_GEMFILE=benchmark/Gemfile bundle exec mini_capybara_driver install-deps chromium` after `bundle install` if Chromium needs system libraries. Pass the number of submissions and rounds as optional arguments, for example `benchmark/run.rb 100 5`.

For disposable containers without Chrome sandbox support, set `CAPYBARA_BENCHMARK_NO_SANDBOX=1`.

## License

Copyright 2014 to 2026 Civilized Discourse Construction Kit, Inc. Distributed under the GNU General Public License, version 2 or any later version.
