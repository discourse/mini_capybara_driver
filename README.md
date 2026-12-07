# Mini Capybara Driver

Mini Capybara Driver runs Capybara system tests in Chromium, Edge, Firefox, Safari, and WebKitGTK.

## Why it’s fast

- **Direct browser commands.** Ruby sends commands directly over each browser’s automation protocol.
- **Fewer round trips.** The driver can find matching elements and check their visibility in a single request.
- **Page reuse.** Where supported and enabled, the driver loads a dedicated empty page and clears cookies and site storage so the next test can use the same tab.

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

Select the shell with `headless: :shell`.

```ruby
require "mini_capybara_driver"

MiniCapybaraDriver.register(:system_browser, browser: :chromium, headless: :shell)
Capybara.default_driver = :system_browser
```

Use `headless: MiniCapybaraDriver.chromium_headless_mode` to prefer an installed shell and fall back to full Chrome in headless mode. `CHROMIUM_PATH` selects full Chrome, and `CHROMIUM_HEADLESS_SHELL_PATH` takes precedence when both are set.

## Supported browsers

| Browser | Installer platforms |
| --- | --- |
| `:chromium` | macOS and Linux x64 or ARM64 |
| `:edge` | macOS and Debian or Ubuntu x64 |
| `:firefox` | macOS and Linux x64 or ARM64 |
| `:safari` | macOS. Setup enables WebDriver for the Safari supplied by macOS. |
| `:webkit` | Debian or Ubuntu. Setup installs WebKitGTK, MiniBrowser, and Xvfb. |

Set `headless: false` for a visible window. Safari always runs with a visible window. See the [Ruby configuration reference](docs/configuration.md) for options and defaults by browser.

## Browser benchmark

This benchmark compares Capybara drivers on Chromium only.

![Wall time, CPU time, and peak process tree RSS by Capybara driver](benchmark/results.png)

Mini Capybara Driver finished fastest and used the least CPU. Peak memory was 1.4% higher than Cuprite, which used the least. [Benchmark setup and commands](benchmark/README.md)

## License

[MIT License](LICENSE.txt)
