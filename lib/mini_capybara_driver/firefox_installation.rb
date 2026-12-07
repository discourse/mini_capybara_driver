# frozen_string_literal: true

require "fileutils"
require "rbconfig"
require "tmpdir"
require_relative "browser_download"
require_relative "browser_versions"

module MiniCapybaraDriver
  class FirefoxInstallation
    class Error < StandardError
    end

    RELEASE = BrowserVersions["firefox"]
    VERSION = RELEASE.fetch("version")
    private_constant :RELEASE, :VERSION

    def installed_path
      return unless platform

      executable = File.join(cache_directory, executable_relative_path)
      executable if File.executable?(executable)
    end

    def install
      raise Error, "Firefox installation supports macOS and Linux on x64 or ARM64." unless platform

      directory = cache_directory
      FileUtils.mkdir_p(File.dirname(directory))
      File.open("#{directory}.lock", "w") do |lock|
        lock.flock(File::LOCK_EX)
        extract(directory) unless installed_path
      end
      installed_path
    rescue SystemCallError, RuntimeError => error
      raise Error, "Firefox installation failed: #{error.message}"
    end

    private

    def platform
      host = RbConfig::CONFIG.fetch("host_os")
      return "mac" if host.include?("darwin")
      return unless host.include?("linux")

      case RbConfig::CONFIG.fetch("host_cpu")
      when "x86_64" then "linux-x86_64"
      when "aarch64", "arm64" then "linux-aarch64"
      end
    end

    def cache_directory
      cache_home = ENV["XDG_CACHE_HOME"] || File.join(Dir.home, ".cache")
      cache = ENV["MINI_CAPYBARA_BROWSER_CACHE"] || File.join(cache_home, "mini_capybara_driver")
      File.expand_path("firefox-#{VERSION}-#{platform}", cache)
    end

    def executable_relative_path
      platform == "mac" ? "Firefox.app/Contents/MacOS/firefox" : "firefox"
    end

    def extract(directory)
      filename = platform == "mac" ? "Firefox%20#{VERSION}.dmg" : "firefox-#{VERSION}.tar.xz"
      sha256 = RELEASE.fetch("sha256").fetch(platform)
      Dir.mktmpdir("firefox-", File.dirname(directory)) do |temporary|
        archive = File.join(temporary, filename)
        url = "https://archive.mozilla.org/pub/firefox/releases/#{VERSION}/#{platform}/en-US/#{filename}"
        BrowserDownload.fetch(url:, destination: archive, sha256:)

        if platform == "mac"
          extracted = File.join(temporary, "browser")
          extract_disk_image(archive:, extracted:, temporary:)
        else
          system("tar", "-xJf", archive, "-C", temporary, exception: true)
          extracted = File.join(temporary, "firefox")
        end
        unless File.executable?(File.join(extracted, executable_relative_path))
          raise Error, "Firefox archive did not contain a runnable browser."
        end

        FileUtils.rm_rf(directory)
        File.rename(extracted, directory)
      end
    end

    def extract_disk_image(archive:, extracted:, temporary:)
      mount = File.join(temporary, "mount")
      Dir.mkdir(mount)
      system("/usr/bin/hdiutil", "attach", archive, "-mountpoint", mount,
             "-nobrowse", "-readonly", out: $stderr, exception: true)
      begin
        FileUtils.mkdir_p(extracted)
        system("/usr/bin/ditto", File.join(mount, "Firefox.app"), File.join(extracted, "Firefox.app"),
               exception: true)
      ensure
        system("/usr/bin/hdiutil", "detach", mount, out: $stderr, exception: true)
      end
    end
  end
end
