# frozen_string_literal: true

require "rbconfig"

module MiniCapybaraDriver
  module SystemDependencies
    class Error < StandardError
    end

    CHROMIUM_PACKAGES = %w[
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
    CHROMIUM_T64 = %w[
      libasound2
      libatk-bridge2.0-0
      libatk1.0-0
      libatspi2.0-0
      libcups2
      libglib2.0-0
    ].freeze
    FIREFOX_PACKAGES = %w[
      xvfb xauth fonts-liberation libdbus-glib-1-2 libnspr4 libnss3
      libx11-xcb1 libxtst6 libpci3 libva2 ffmpeg
    ].freeze
    FIREFOX_T64 = %w[libasound2 libgtk-3-0].freeze
    EDGE_PACKAGES = %w[xvfb xauth ffmpeg].freeze
    WEBKIT_PACKAGES = %w[webkit2gtk-driver xvfb xauth].freeze
    T64_RELEASE = { "debian" => 13, "ubuntu" => 24 }.freeze
    private_constant :CHROMIUM_PACKAGES, :CHROMIUM_T64, :FIREFOX_PACKAGES, :FIREFOX_T64,
                     :EDGE_PACKAGES, :WEBKIT_PACKAGES, :T64_RELEASE

    def self.install(browser, package: nil, with_deps: true)
      unless RbConfig::CONFIG.fetch("host_os").include?("linux")
        raise Error, "WebKitGTK installation requires Debian or Ubuntu." if browser == :webkit
        return
      end

      release = File.read("/etc/os-release").scan(/^(ID|VERSION_ID)="?([a-z0-9.]+)"?$/).to_h
      threshold = T64_RELEASE[release["ID"]]
      version = release["VERSION_ID"]
      unless threshold && version
        raise Error, "Browser package installation supports Debian and Ubuntu."
      end

      packages, renamed =
        case browser
        when :chromium then [CHROMIUM_PACKAGES, CHROMIUM_T64]
        when :firefox then [FIREFOX_PACKAGES, FIREFOX_T64]
        when :edge then [with_deps ? EDGE_PACKAGES : [], []]
        when :webkit then [WEBKIT_PACKAGES, []]
        end
      renamed = renamed.map { |library| "#{library}t64" } if version.to_i >= threshold
      sudo = Process.uid.zero? ? [] : ["sudo"]
      system(*sudo, "apt-get", "update", out: $stderr, exception: true)
      system(*sudo, "env", "DEBIAN_FRONTEND=noninteractive", "apt-get", "install", "-y",
             "--no-install-recommends", *packages, *renamed, *Array(package),
             out: $stderr, exception: true)
    rescue RuntimeError, SystemCallError => error
      raise Error, "#{browser} package installation failed: #{error.message}"
    end
  end
end
