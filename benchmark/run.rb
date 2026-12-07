# frozen_string_literal: true

require "json"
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
    puts "#{@rounds} runs per driver, #{@iterations} examples of each workflow per run"
    puts Gem.loaded_specs.values_at("mini_capybara_driver", "capybara", "selenium-webdriver",
                                    "capybara-playwright-driver", "cuprite").map { |gem| gem.full_name }.join(", ")

    results = DRIVERS.to_h { |driver| [driver, []] }
    Dir.mktmpdir("capybara-benchmark-") do |directory|
      chromedriver = prepare_chromedriver(version:, directory:)
      @rounds.times do |round|
        DRIVERS.rotate(round).each do |driver|
          metrics = measure(driver:, chromium:, chromedriver:, playwright_cli:)
          results.fetch(driver) << metrics
          warn format(
            "Run %d, %s: %.2f s startup, %.2f s form, %.2f s issues, %.2f s wall, %.2f s CPU, %.1f MiB peak RSS",
            round + 1, driver, *metrics,
          )
        end
      end
    end

    puts "| Driver | Startup (s) | Form (s) | Issues (s) | Wall time (s) | CPU time (s) | Peak tree RSS (MiB) |"
    puts "| --- | ---: | ---: | ---: | ---: | ---: | ---: |"
    results.each do |driver, runs|
      puts format("| %s | %.2f | %.2f | %.2f | %.2f | %.2f | %.1f |", driver, *runs.transpose.map { |values| median(values) })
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
    worker = File.join(__dir__, "flow.rb")
    Open3.popen3(
      { "LC_ALL" => "C" },
      "/usr/bin/time", "-p", RbConfig.ruby, "-EUTF-8", worker, driver, chromium, chromedriver, playwright_cli, @iterations.to_s,
    ) do |stdin, stdout, stderr, process|
      stdin.close
      result_reader = Thread.new { stdout.read }
      error_reader = Thread.new { stderr.read }
      peak_rss_kib = 0
      until process.join(0.1)
        peak_rss_kib = [peak_rss_kib, process_tree_rss_kib(process.pid)].max
      end

      output = result_reader.value
      error = error_reader.value
      abort "#{driver} failed\n#{output}#{error}" unless process.value.success?
      real, user, system = %w[real user sys].map { |key| Float(error[/^\s*#{key}\s+(\d+\.\d+)/, 1]) }
      [*JSON.parse(output), real, user + system, peak_rss_kib / 1024.0]
    end
  end

  def process_tree_rss_kib(root_pid)
    children = Hash.new { |entries, parent| entries[parent] = [] }
    rss_by_pid = {}
    capture("ps", "-axo", "pid=,ppid=,rss=").each_line do |line|
      pid, parent, rss = line.split.map(&:to_i)
      next unless rss

      children[parent] << pid
      rss_by_pid[pid] = rss
    end

    descendants = [root_pid]
    total = 0
    while (pid = descendants.pop)
      total += rss_by_pid.fetch(pid, 0)
      descendants.concat(children[pid])
    end
    total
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
rounds = Integer(ARGV.fetch(1, "4"))
abort "Usage: ruby benchmark/run.rb [positive iterations] [positive rounds]" unless iterations.positive? && rounds.positive?

DriverBenchmark.new(iterations:, rounds:).run
