# frozen_string_literal: true

require "mini_capybara_driver/chromium_installation"
require "open3"
require "playwright"
require "rbconfig"
require "tmpdir"
require "zip"

class DriverBenchmark
  DRIVERS = %w[mini_capybara_driver selenium playwright cuprite].freeze
  private_constant :DRIVERS

  def initialize(iterations:, rounds:)
    @iterations = iterations
    @rounds = rounds
    @mac = RbConfig::CONFIG.fetch("host_os").include?("darwin")
  end

  def run
    abort "The benchmark requires /usr/bin/time." unless File.executable?("/usr/bin/time")

    chromium = MiniCapybaraDriver::ChromiumInstallation.new.install
    version = capture(chromium, "--version").strip[/\d+(?:\.\d+){3}/]
    abort "Could not determine the Chrome for Testing version" unless version

    playwright_cli = prepare_playwright
    puts "Ruby #{RUBY_VERSION}, Chrome for Testing #{version}"
    puts "#{@rounds} runs per driver, #{@iterations} form submissions per run"
    puts Gem.loaded_specs.values_at("mini_capybara_driver", "capybara", "selenium-webdriver",
                                    "capybara-playwright-driver", "cuprite").map { |gem| gem.full_name }.join(", ")

    results = DRIVERS.to_h { |driver| [driver, []] }
    Dir.mktmpdir("capybara-benchmark-") do |directory|
      chromedriver = prepare_chromedriver(version:, directory:)
      @rounds.times do |round|
        DRIVERS.rotate(round).each do |driver|
          metrics = measure(driver:, chromium:, chromedriver:, playwright_cli:)
          results.fetch(driver) << metrics
          warn format("Run %d, %s: %.2f s wall, %.2f s CPU, %.1f MiB max RSS", round + 1, driver, *metrics)
        end
      end
    end

    puts "| Driver | Wall time (s) | CPU time (s) | Max RSS (MiB) |"
    puts "| --- | ---: | ---: | ---: |"
    results.each do |driver, runs|
      puts format("| %s | %.2f | %.2f | %.1f |", driver, *runs.transpose.map { |values| median(values) })
    end
  end

  private

  def prepare_chromedriver(version:, directory:)
    arm = RbConfig::CONFIG.fetch("host_cpu").match?(/\A(?:arm64|aarch64)\z/)
    platform = @mac ? (arm ? "mac-arm64" : "mac-x64") : (arm ? "linux-arm64" : "linux64")
    archive = File.join(directory, "driver.zip")
    url = "https://storage.googleapis.com/chrome-for-testing-public/#{version}/#{platform}/chromedriver-#{platform}.zip"
    system("curl", "--fail", "--silent", "--show-error", "--location", "--output", archive, url, exception: true)
    Zip::File.extract_all(archive, directory)
    executable = File.join(directory, "chromedriver-#{platform}", "chromedriver")
    File.chmod(0o755, executable)
    executable
  end

  def prepare_playwright
    executable = File.join(__dir__, "node_modules", ".bin", "playwright")
    version = Playwright::COMPATIBLE_PLAYWRIGHT_VERSION.strip
    if !File.executable?(executable) || capture(executable, "--version").strip != "Version #{version}"
      system("npm", "install", "--prefix", __dir__, "--no-save", "--package-lock=false",
             "--ignore-scripts", "playwright@#{version}", exception: true)
    end
    executable
  end

  def measure(driver:, chromium:, chromedriver:, playwright_cli:)
    timing = @mac ? %w[-p -l] : ["-f", "BENCHMARK_TIME %e %U %S %M"]
    worker = File.join(__dir__, "flow.rb")
    output, error, status = Open3.capture3(
      "/usr/bin/time", *timing, RbConfig.ruby, worker, driver, chromium, chromedriver, playwright_cli, @iterations.to_s,
    )
    abort "#{driver} failed\n#{output}#{error}" unless status.success?

    if @mac
      real, user, system = %w[real user sys].map { |key| Float(error[/^\s*#{key}\s+(\d+\.\d+)/, 1]) }
      bytes = Integer(error[/^\s*(\d+)\s+maximum resident set size/, 1])
    else
      real, user, system, kibibytes = error.match(/^BENCHMARK_TIME (\S+) (\S+) (\S+) (\S+)/).captures.map { |n| Float(n) }
      bytes = kibibytes * 1024
    end
    [real, user + system, bytes / (1024.0 * 1024)]
  end

  def capture(*command)
    output, error, status = Open3.capture3(*command)
    abort "#{command.first} failed\n#{error}" unless status.success?

    output
  end

  def median(values)
    middle = values.length / 2
    sorted = values.sort
    values.length.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0
  end
end

iterations = Integer(ARGV.fetch(0, "50"))
rounds = Integer(ARGV.fetch(1, "3"))
abort "Usage: ruby benchmark/run.rb [positive iterations] [positive rounds]" unless iterations.positive? && rounds.positive?

DriverBenchmark.new(iterations:, rounds:).run
