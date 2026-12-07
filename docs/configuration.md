# Driver configuration

Pass Ruby keyword arguments to `MiniCapybaraDriver.register`. A registration block can supply options when Capybara creates a driver.

```ruby
MiniCapybaraDriver.register(
  :mobile,
  browser: :chromium,
  mobile: true,
  viewport: { width: 393, height: 852 },
  device_scale_factor: 3,
)
```

## Common options

| Option | Default and behavior |
| --- | --- |
| `browser:` | Required. Use `:chromium`, `:edge`, `:firefox`, `:safari`, or `:webkit`. |
| `headless:` | `true` for Chromium, Edge, Firefox, and WebKitGTK. Use `false` for a visible window. Safari runs with a visible window. Chromium also accepts `:shell` for Chrome Headless Shell. |
| `executable:` | The driver finds installed Chromium, Edge, and Firefox binaries. Pass a path to override discovery. |
| `mobile:` | `false`. Enables touch emulation and a mobile viewport in Chromium, Edge, and Firefox. |
| `color_scheme:` | The browser default. Chromium, Edge, and Firefox accept `:light` and `:dark`. |
| `document_ready_script:` | Optional JavaScript expression that returns true when the application is ready after navigation. With no expression, the driver waits for the document load. |
| `settle_script:` | Optional JavaScript function that receives a timeout in milliseconds. The driver awaits it at its navigation and interaction wait points. The application defines what counts as settled. |

## Chromium and Edge options

| Option | Default and behavior |
| --- | --- |
| `args:` | An empty list. Adds arguments to the driver’s standard Chromium launch flags. |
| `viewport:` | A hash with `width:` and `height:` in CSS pixels. Defaults to 1400 × 1400 on desktop or 390 × 664 on mobile. |
| `device_scale_factor:` | `1` on desktop or `3` on mobile. Overrides the pixel density of the emulated viewport. |
| `mobile_user_agent:` | The browser’s user agent. Applies an override when `mobile: true`. |
| `override_viewport:` | `true`. Set to `false` to leave device metrics under the browser’s control. |
| `preload_script:` | Optional JavaScript that runs in each new document before page scripts. |
| `block_service_workers:` | `false`. Set to `true` to block registration of service workers. Required for tab reuse. |
| `persistent_profile:` | Uses the browser’s default context within its temporary profile. Defaults to `true` with `headless: :shell` and `false` otherwise. |
| `reuse_page:` | Defaults to `true` with `headless: :shell` and `false` otherwise. Call `with_page_reuse(reset_url:) { Capybara.reset_session! }` with an application reset URL to let the driver keep a tab after clearing state. The driver replaces the tab when it cannot verify safe reuse. |
| `fresh_context_on_reset:` | `true` for Edge and `false` for Chromium. Creates a fresh browser context on reset and disables tab reuse. |
| `track_network:` | `false`. Tracks requests from page startup for network idle waits. Disables tab reuse. |
| `download_root:` | The system temporary directory. Choose a parent directory for the driver’s temporary downloads. |
| `ffmpeg_path:` | `ffmpeg` on `PATH`. Used when recording video. |
| `browser_log:` | Discard Chrome’s process error output. Supply a file path to capture it. |
| `slow_motion_ms:` | `0`. Adds a delay in milliseconds before browser commands for debugging. |
| `direct_eval:` | `false`. Uses direct CDP evaluation for functions without arguments or a target element when enabled. |

## Firefox, Safari, and WebKitGTK options

| Option | Browser and behavior |
| --- | --- |
| `endpoint:` | Firefox, Safari, and WebKitGTK. Connect to an existing browser or driver service. |
| `allowed_hosts:` | Firefox. Optional hosts to allow alongside loopback and the Capybara server. |
| `track_network:` | Firefox. Defaults to `false`. Tracks requests from page startup. |
| `driver_path:` | Safari and WebKitGTK. Override the system WebDriver executable. |
| `browser_path:` | WebKitGTK. Override the MiniBrowser executable. |
| `download_directory:` | Safari and WebKitGTK. Supply the directory used by the browser for downloaded files. |
| `session_scope:` | Safari and WebKitGTK. A callable whose return value scopes the caching of driver startup errors. |

## Preinstalled Chromium

On Linux, an image can place the gem’s versioned browser cache at `/usr/local/share/mini_capybara_driver`. Copy the cache directory produced by `mini_capybara_driver install`. Installation and browser launch both reuse the matching binary there.
