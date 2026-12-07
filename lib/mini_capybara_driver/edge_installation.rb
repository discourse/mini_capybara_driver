# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"
require_relative "browser_download"
require_relative "system_dependencies"

module MiniCapybaraDriver
  module EdgeInstallation
    class Error < StandardError
    end

    VERSION = "158.0.4370.61"
    MAC_EXECUTABLE = "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"
    LINUX_EXECUTABLE = "/usr/bin/microsoft-edge"
    private_constant :VERSION, :MAC_EXECUTABLE, :LINUX_EXECUTABLE

    def self.executable
      RbConfig::CONFIG.fetch("host_os").include?("darwin") ? MAC_EXECUTABLE : LINUX_EXECUTABLE
    end

    def self.install(with_deps:)
      host = RbConfig::CONFIG.fetch("host_os")
      mac = host.include?("darwin")
      unless mac || (host.include?("linux") && RbConfig::CONFIG.fetch("host_cpu") == "x86_64")
        raise Error, "Microsoft Edge installation supports macOS and x64 Debian or Ubuntu."
      end

      if current_version?
        SystemDependencies.install(:edge) if with_deps && !mac
      else
        Dir.mktmpdir("edge-") do |temporary|
          if mac
            package = File.join(temporary, "edge.pkg")
            BrowserDownload.fetch(
              url: "https://msedge.sf.dl.delivery.mp.microsoft.com/filestreamingservice/files/055d4b52-0a26-424a-bd8c-e1a26c5072bf/MicrosoftEdge-#{VERSION}.pkg",
              destination: package,
              sha256: "16ef2d9eb4ed259a618309d7051282a7c8d2c984377c69e8058daf5b7dd9a1f8",
            )
            sudo = Process.uid.zero? ? [] : ["sudo"]
            system(*sudo, "/usr/sbin/installer", "-pkg", package, "-target", "/",
                   out: $stderr, exception: true)
          else
            filename = "microsoft-edge-stable_#{VERSION}-1_amd64.deb"
            package = File.join(temporary, filename)
            BrowserDownload.fetch(
              url: "https://packages.microsoft.com/repos/edge/pool/main/m/microsoft-edge-stable/#{filename}",
              destination: package,
              sha256: "2b4e9c76fbf4031d98141193912763a3df9d7f5aa82fe8c1a10f3f58e1968edf",
            )
            SystemDependencies.install(:edge, package:, with_deps:)
          end
        end
      end

      raise Error, "Microsoft Edge installer did not produce a runnable browser." unless File.executable?(executable)

      executable
    rescue RuntimeError, SystemCallError => error
      raise Error, "Microsoft Edge installation failed: #{error.message}"
    end

    def self.current_version?
      return false unless File.executable?(executable)

      output, _, status = Open3.capture3(executable, "--version")
      installed = output[/\d+(?:\.\d+){3}/]
      status.success? && installed && Gem::Version.new(installed) >= Gem::Version.new(VERSION)
    end
    private_class_method :current_version?
  end
end
