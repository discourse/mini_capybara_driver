# frozen_string_literal: true

require_relative "chromium_installation"

module MiniCapybaraDriver
  module ChromiumSystemDependencies
    PACKAGES = %w[
      ffmpeg
      xvfb
      xauth
      fonts-noto-color-emoji
      fonts-unifont
      libfontconfig1
      libfreetype6
      xfonts-scalable
      fonts-liberation
      fonts-ipafont-gothic
      fonts-wqy-zenhei
      fonts-tlwg-loma-otf
      fonts-freefont-ttf
      libcairo2
      libdbus-1-3
      libdrm2
      libgbm1
      libnspr4
      libnss3
      libpango-1.0-0
      libx11-6
      libxcb1
      libxcomposite1
      libxdamage1
      libxext6
      libxfixes3
      libxkbcommon0
      libxrandr2
    ].freeze
    RENAMED_LIBRARIES = %w[
      libasound2
      libatk-bridge2.0-0
      libatk1.0-0
      libatspi2.0-0
      libcups2
      libglib2.0-0
    ].freeze
    T64_RELEASE = { "debian" => 13, "ubuntu" => 24 }.freeze
    private_constant :PACKAGES, :RENAMED_LIBRARIES, :T64_RELEASE

    def self.install
      return unless RbConfig::CONFIG.fetch("host_os").include?("linux")

      release = File.read("/etc/os-release").scan(/^(ID|VERSION_ID)="?([a-z0-9.]+)"?$/).to_h
      threshold = T64_RELEASE[release["ID"]]
      version = release["VERSION_ID"]
      unless threshold && version
        raise ChromiumInstallation::Error, "Chromium dependency installation supports Debian and Ubuntu."
      end

      libraries = version.to_i >= threshold ? RENAMED_LIBRARIES.map { |package| "#{package}t64" } : RENAMED_LIBRARIES
      sudo = Process.uid.zero? ? [] : ["sudo"]
      system(*sudo, "apt-get", "update", out: $stderr, exception: true)
      system(*sudo, "env", "DEBIAN_FRONTEND=noninteractive", "apt-get", "install", "-y",
             "--no-install-recommends", *PACKAGES, *libraries, out: $stderr, exception: true)
    rescue RuntimeError, SystemCallError => error
      raise ChromiumInstallation::Error, "Chromium dependency installation failed: #{error.message}"
    end
  end
end
