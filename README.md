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

## Browser benchmark

Mini Capybara Driver completed the combined workload fastest, led startup and issue editing, and used the least CPU time. Selenium completed the form workflow fastest. Cuprite had the lowest sampled peak RSS.

| Driver | Total wall (s) | CPU (s) | Peak tree RSS (MiB) | Startup (s) | Form (s) | Issues (s) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Mini Capybara Driver 0.1.0 | 19.16 | 8.72 | 1153.8 | 0.59 | 6.78 | 11.70 |
| Selenium 4.54.0 | 23.32 | 26.45 | 2837.6 | 0.78 | 6.02 | 16.28 |
| Playwright adapter 0.5.15 | 35.58 | 67.62 | 1228.3 | 1.09 | 12.12 | 22.34 |
| Cuprite 1.0 | 48.69 | 45.28 | 943.1 | 0.73 | 16.99 | 30.85 |

The table shows medians of four serial samples per driver with the driver order rotated each round. The benchmark ran on a Mac Studio (M4 Max, macOS 26.6.2) with Ruby 3.4.9 and the same headless Chrome for Testing 156.0.8078.4 binary for all drivers. It uses Mini Capybara Driver from the repository checkout.

Each sample starts a fresh worker and browser, verifies 50 local form submissions, then filters and edits issues 50 times in a small app that uses asynchronous requests. The benchmark resets the Capybara session after each example and verifies that Mini Capybara Driver reuses the page on each reset.

Startup runs from the worker's first statement to its readiness check. Total wall time includes browser shutdown. CPU time is user plus system time. Peak tree RSS is the largest observed sum of resident memory across the timed process tree, including the browser, sampled roughly every 100 ms. Shared memory can count toward the RSS of multiple processes.

Run from a repository checkout on macOS or Linux with Node.js, npm, and `/usr/bin/time` available.

```sh
BUNDLE_GEMFILE=benchmark/Gemfile bundle install
BUNDLE_GEMFILE=benchmark/Gemfile bundle exec ruby benchmark/run.rb
```

On Debian or Ubuntu, `/usr/bin/time` comes from the `time` package. Use `BUNDLE_GEMFILE=benchmark/Gemfile bundle exec mini_capybara_driver install-deps chromium` after `bundle install` if Chromium needs system libraries. Pass the number of examples per workflow and the number of rounds as optional arguments, for example `benchmark/run.rb 100 5`.

For disposable containers without Chrome sandbox support, set `CAPYBARA_BENCHMARK_NO_SANDBOX=1`.

## License

Copyright 2014 to 2026 Civilized Discourse Construction Kit, Inc. Distributed under the GNU General Public License, version 2 or any later version.
