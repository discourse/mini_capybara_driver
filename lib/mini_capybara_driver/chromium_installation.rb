# frozen_string_literal: true

require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"
require_relative "browser_versions"

module MiniCapybaraDriver
  class ChromiumInstallation
    class Error < StandardError
    end

    VERSION = BrowserVersions["chromium"].fetch("version")
    CACHE_NAME = "mini_capybara_driver"
    private_constant :VERSION, :CACHE_NAME

    attr_reader :cache_directory

    def initialize(headless_shell: false)
      @binary = headless_shell ? "chrome-headless-shell" : "chrome"
      @override = headless_shell ? "CHROMIUM_HEADLESS_SHELL_PATH" : "CHROMIUM_PATH"
      @explicit_path = ENV[@override]
      cache_home = ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache")
      @cache = File.expand_path(ENV["MINI_CAPYBARA_BROWSER_CACHE"] || File.join(cache_home, CACHE_NAME))
      image_cache = ENV["MINI_CAPYBARA_BROWSER_IMAGE_CACHE"]
      @image_caches = image_cache ? [File.expand_path(image_cache)] : [File.expand_path(cache_home), "/usr/local/share"]
      return if @explicit_path && !@explicit_path.empty?

      @platform = platform
      @archive_directory = "#{@binary}-#{@platform}"
      @directory_name = "#{@binary}-#{VERSION}-#{@platform}"
      @cache_directory = File.join(@cache, @directory_name)
      @executable =
        if @platform.start_with?("mac-") && !headless_shell
          "Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing"
        else
          @binary
        end
    end

    def path
      installed_executable || raise(Error, "Chromium #{VERSION} is unavailable. Run `#{install_command}`.")
    end

    def installed?
      !installed_executable.nil?
    end

    def install
      executable = installed_executable
      return executable if executable

      FileUtils.mkdir_p(@cache)
      File.open(File.join(@cache, ".#{@directory_name}.lock"), "w") do |lock|
        lock.flock(File::LOCK_EX)
        download unless executable?(cached_executable)
      end
      cached_executable
    end

    private

    def platform
      arm = RbConfig::CONFIG.fetch("host_cpu").match?(/\A(?:arm64|aarch64)\z/)
      case RbConfig::CONFIG.fetch("host_os")
      when /linux/
        arm ? "linux-arm64" : "linux64"
      when /darwin/
        arm ? "mac-arm64" : "mac-x64"
      else
        raise Error, "Set #{@override} to a Chromium executable on this platform."
      end
    end

    def installed_executable
      if @explicit_path && !@explicit_path.empty?
        unless executable?(@explicit_path)
          raise Error, "#{@override} is not executable: #{@explicit_path}"
        end
        return File.expand_path(@explicit_path)
      end
      return cached_executable if executable?(cached_executable)

      image_executable
    end

    def cached_executable = File.join(@cache_directory, @executable)

    def executable?(path) = File.file?(path) && File.executable?(path)

    def image_executable
      @image_caches.each do |cache|
        executable = File.join(cache, CACHE_NAME, @directory_name, @executable)
        return executable if executable?(executable)
      end
      return unless @platform.start_with?("linux")

      Dir.glob(File.join(@image_caches.first, "*", "*", @archive_directory, @executable)).find do |candidate|
        next false unless executable?(candidate)

        output, _, status = Open3.capture3(candidate, "--version")
        status.success? && output.strip == "Google Chrome for Testing #{VERSION}"
      rescue Errno::ENOENT
        false
      end
    end

    def download
      Dir.mktmpdir("chromium-", @cache) do |temporary|
        archive = File.join(temporary, "browser.zip")
        url = "https://storage.googleapis.com/chrome-for-testing-public/#{VERSION}/#{@platform}/#{@archive_directory}.zip"
        system("curl", "--fail", "--location", "--retry", "3", "--silent", "--show-error",
               "--output", archive, url, exception: true)
        if @platform.start_with?("mac-")
          system("/usr/bin/ditto", "-x", "-k", archive, temporary, exception: true)
        else
          require "zip"
          Zip::File.extract_all(archive, temporary)
        end
        extracted = File.join(temporary, @archive_directory)
        unless executable?(File.join(extracted, @executable))
          raise Error, "Chromium archive did not contain #{@executable}."
        end

        FileUtils.rm_rf(@cache_directory)
        File.rename(extracted, @cache_directory)
      end
    rescue RuntimeError, SystemCallError => error
      raise Error, "Chromium #{VERSION} installation failed: #{error.message}"
    end

    def install_command
      command = "mini_capybara_driver install chromium"
      command += " --headless-shell" if @binary == "chrome-headless-shell"
      command
    end
  end
end
