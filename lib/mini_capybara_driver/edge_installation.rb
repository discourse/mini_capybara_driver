# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"
require_relative "browser_download"
require_relative "browser_versions"
require_relative "system_dependencies"

module MiniCapybaraDriver
  module EdgeInstallation
    class Error < StandardError
    end

    RELEASE = BrowserVersions["edge"]
    VERSION = Gem::Version.new(RELEASE.fetch("version"))
    MAC_EXECUTABLE = "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"
    LINUX_EXECUTABLE = "/usr/bin/microsoft-edge"
    private_constant :RELEASE, :VERSION, :MAC_EXECUTABLE, :LINUX_EXECUTABLE

    def self.executable
      RbConfig::CONFIG.fetch("host_os").include?("darwin") ? MAC_EXECUTABLE : LINUX_EXECUTABLE
    end

    def self.install(with_deps:, exact: false)
      host = RbConfig::CONFIG.fetch("host_os")
      mac = host.include?("darwin")
      unless mac || (host.include?("linux") && RbConfig::CONFIG.fetch("host_cpu") == "x86_64")
        raise Error, "Microsoft Edge installation supports macOS and x64 Debian or Ubuntu."
      end

      installed = installed_version
      if exact && installed && installed > VERSION
        raise Error, "Microsoft Edge #{installed} is installed. Use a clean runner to test the pinned version #{VERSION}."
      elsif installed && installed >= VERSION
        SystemDependencies.install(:edge) if with_deps && !mac
      else
        Dir.mktmpdir("edge-") do |temporary|
          artifact = RELEASE.fetch("artifacts").fetch(mac ? "mac" : "linux")
          package = File.join(temporary, mac ? "edge.pkg" : "edge.deb")
          BrowserDownload.fetch(url: artifact.fetch("url"), destination: package, sha256: artifact.fetch("sha256"))
          if mac
            sudo = Process.uid.zero? ? [] : ["sudo"]
            system(*sudo, "/usr/sbin/installer", "-pkg", package, "-target", "/",
                   out: $stderr, exception: true)
          else
            SystemDependencies.install(:edge, package:, with_deps:)
          end
        end
      end

      raise Error, "Microsoft Edge installer did not produce a runnable browser." unless File.executable?(executable)
      if exact && installed_version != VERSION
        raise Error, "Microsoft Edge #{VERSION} is required for an exact installation."
      end

      executable
    rescue RuntimeError, SystemCallError => error
      raise Error, "Microsoft Edge installation failed: #{error.message}"
    end

    def self.installed_version
      return unless File.executable?(executable)

      output, _, status = Open3.capture3(executable, "--version")
      installed = output[/\d+(?:\.\d+){3}/]
      Gem::Version.new(installed) if status.success? && installed
    end
    private_class_method :installed_version
  end
end
