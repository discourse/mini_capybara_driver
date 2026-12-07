# Chromium benchmark

Each sample starts a fresh worker and browser, submits 50 forms, then filters and edits issues 50 times in an app that sends asynchronous requests. It resets Capybara after each example and verifies page reuse for Mini Capybara Driver.

The chart reports medians of four serial samples per driver. It combines the rotated comparison at `c5c2558` with four samples for Mini Capybara Driver at `98e3bfe`. All drivers used Ruby 4.0.10, Chrome for Testing 156.0.8078.4 in headless mode, and a 1400 × 1400 viewport at device pixel ratio 1. Runs took place in an ARM64 Linux container on an M4 Max Mac Studio. [Driver versions](Gemfile.lock)

Wall time includes browser startup and shutdown. CPU time is user plus system time. Peak RSS is the largest sampled sum of resident memory across the worker and browser process tree, roughly every 100 ms. This can count shared memory more than once.

Run from the repository root on macOS or Linux with Node.js, npm, and `/usr/bin/time`. Chart generation also requires Matplotlib.

```sh
BUNDLE_GEMFILE=benchmark/Gemfile bundle install
BUNDLE_GEMFILE=benchmark/Gemfile bundle exec ruby benchmark/run.rb | tee results.log
python3 benchmark/plot.py results.log benchmark/results.png
```

On Debian and Ubuntu, the `time` package provides `/usr/bin/time`. If Chromium needs system libraries, run `BUNDLE_GEMFILE=benchmark/Gemfile bundle exec mini_capybara_driver install-deps chromium`. In a disposable container without Chrome sandbox support, set `CAPYBARA_BENCHMARK_NO_SANDBOX=1`. To change the examples per workflow and rounds, pass both counts to `benchmark/run.rb`.
