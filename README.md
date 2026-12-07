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

## Benchmarks

### Discourse Core system tests

Mini Capybara Driver used 36% less wall time than Capybara Selenium for the full Core system test job. Both runs used the same 2,123 examples, seed `54380`, and eight workers with Chrome Headless Shell 156.0.8078.4 in Docker on a Mac Studio M4 Max. [Discourse revision](https://github.com/discourse/discourse/commit/bd17dd2ed046573119d32277916d5643ea2cb52b)

| Driver | Wall time (s) | CPU time (s) | Peak container working set (GiB) | Failures at exit |
| --- | ---: | ---: | ---: | ---: |
| Mini Capybara Driver 0.1.0 | 308.27 | 2,806.56 | 15.73 | 0 |
| Capybara Selenium 4.54.0 | 483.97 | 4,327.01 | 24.49 | 23 |

Both Mini Capybara Driver failures passed on retry. Selenium used a compatibility adapter for Discourse's browser helpers, and 15 of its failed examples took at least 20 seconds each. Among the 2,096 examples that passed on the first attempt with both drivers, median example time was 0.84 seconds for Mini Capybara Driver and 1.19 seconds for Selenium.

### Local form benchmark

Each sample starts Ruby and a browser, submits and checks a local form 50 times, resets the Capybara session after each submission, and exits. The benchmark checks that Mini Capybara Driver reuses the page on every reset.

Medians of three serial runs on a Mac Studio (M4 Max, macOS 26.6.2), with Ruby 3.4.9 and the same headless Chrome for Testing 156.0.8078.4 binary for all drivers. CPU time is user plus system time. Max RSS is the peak reported by `/usr/bin/time` for a single process.

| Driver | Wall time (s) | CPU time (s) | Max RSS (MiB) |
| --- | ---: | ---: | ---: |
| Mini Capybara Driver 0.1.0 | 7.88 | 4.56 | 218.4 |
| Selenium 4.54.0 | 7.08 | 6.17 | 232.4 |
| Playwright adapter 0.5.15 | 13.26 | 25.63 | 214.9 |
| Cuprite 1.0 | 18.09 | 21.82 | 216.1 |

Run from a repository checkout on macOS or Linux with Node.js, npm, and `/usr/bin/time` available.

```sh
BUNDLE_GEMFILE=benchmark/Gemfile bundle install
BUNDLE_GEMFILE=benchmark/Gemfile bundle exec ruby benchmark/run.rb
```

On Debian or Ubuntu, `/usr/bin/time` comes from the `time` package. Use `BUNDLE_GEMFILE=benchmark/Gemfile bundle exec mini_capybara_driver install-deps chromium` after `bundle install` if Chromium needs system libraries. Pass the number of submissions and rounds as optional arguments, for example `benchmark/run.rb 100 5`.

For disposable containers without Chrome sandbox support, set `CAPYBARA_BENCHMARK_NO_SANDBOX=1`.

## License

Copyright 2014 to 2026 Civilized Discourse Construction Kit, Inc. Distributed under the GNU General Public License, version 2 or any later version.
