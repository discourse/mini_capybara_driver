# frozen_string_literal: true

require "json"
require "open3"
require "rubygems/version"
require "uri"

class BrowserVersionUpdate
  CHROME_FEED = "https://googlechromelabs.github.io/chrome-for-testing/last-known-good-versions-with-downloads.json"
  FIREFOX_FEED = "https://product-details.mozilla.org/1.0/firefox_versions.json"
  EDGE_FEED = "https://edgeupdates.microsoft.com/api/products?view=enterprise"
  CHROMIUM_PLATFORMS = %w[linux64 linux-arm64 mac-x64 mac-arm64].freeze
  EDGE_PLATFORMS = {
    "linux" => ["Linux", "x64", "deb", "packages.microsoft.com"],
    "mac" => ["MacOS", "universal", "pkg", "msedge.sf.dl.delivery.mp.microsoft.com"],
  }.freeze
  private_constant :CHROME_FEED, :FIREFOX_FEED, :EDGE_FEED, :CHROMIUM_PLATFORMS, :EDGE_PLATFORMS

  def run(root)
    directory = File.join(root, "lib", "mini_capybara_driver")
    manifest_path = File.join(directory, "browser_versions.json")
    current = JSON.parse(File.read(manifest_path))
    releases = {
      "chromium" => chromium(current.fetch("chromium")),
      "firefox" => firefox(current.fetch("firefox")),
      "edge" => edge(current.fetch("edge")),
    }
    return if releases == current

    version_path = File.join(directory, "version.rb")
    version_source = File.read(version_path)
    match = version_source.match(/VERSION = "(\d+)\.(\d+)\.(\d+)"/)
    raise "Could not read the gem version" unless match

    major, minor, patch = match.captures
    File.write(manifest_path, "#{JSON.pretty_generate(releases)}\n")
    File.write(version_path, version_source.sub(match[0], %(VERSION = "#{major}.#{minor}.#{patch.to_i + 1}")))

    releases.each do |browser, release|
      previous = current.fetch(browser).fetch("version")
      version = release.fetch("version")
      puts "#{browser} #{previous} → #{version}" if version != previous
    end
  end

  private

  def chromium(current)
    stable = JSON.parse(fetch(CHROME_FEED)).fetch("channels").fetch("Stable")
    version = stable.fetch("version")
    return current unless newer?(version, current)

    %w[chrome chrome-headless-shell].each do |binary|
      published = stable.fetch("downloads").fetch(binary).map { |asset| asset.fetch("platform") }
      missing = CHROMIUM_PLATFORMS - published
      raise "Chromium #{version} is missing #{binary} for #{missing.join(', ')}" unless missing.empty?
    end
    { "version" => version }
  end

  def firefox(current)
    version = JSON.parse(fetch(FIREFOX_FEED)).fetch("LATEST_FIREFOX_VERSION")
    return current unless newer?(version, current)

    text = fetch("https://archive.mozilla.org/pub/firefox/releases/#{version}/SHA256SUMS")
    checksums = text.scan(/^([0-9a-f]{64})\s+(.+)$/).to_h { |hash, path| [path, hash] }
    paths = {
      "linux-x86_64" => "linux-x86_64/en-US/firefox-#{version}.tar.xz",
      "linux-aarch64" => "linux-aarch64/en-US/firefox-#{version}.tar.xz",
      "mac" => "mac/en-US/Firefox #{version}.dmg",
    }
    { "version" => version, "sha256" => paths.transform_values { |path| checksums.fetch(path) } }
  end

  def edge(current)
    stable = JSON.parse(fetch(EDGE_FEED)).find { |channel| channel.fetch("Product") == "Stable" }
    versions = stable.fetch("Releases").group_by { |release| release.fetch("ProductVersion") }
    versions.keys.sort_by { |version| Gem::Version.new(version) }.reverse_each do |version|
      break unless newer?(version, current)

      artifacts = EDGE_PLATFORMS.transform_values do |platform, architecture, format, host|
        release = versions.fetch(version).find do |candidate|
          candidate.fetch("Platform") == platform && candidate.fetch("Architecture") == architecture
        end
        artifact = release&.fetch("Artifacts")&.find { |asset| asset.fetch("ArtifactName") == format }
        next unless artifact

        url = URI(artifact.fetch("Location"))
        sha256 = artifact.fetch("Hash").downcase
        unless url.scheme == "https" && url.host == host && artifact.fetch("HashAlgorithm") == "SHA256" &&
               sha256.match?(/\A[0-9a-f]{64}\z/)
          raise "Invalid Edge #{version} #{format} download metadata"
        end
        { "url" => url.to_s, "sha256" => sha256 }
      end
      return { "version" => version, "artifacts" => artifacts } if artifacts.values.all?
    end
    current
  end

  def newer?(version, current)
    raise "Invalid browser version #{version.inspect}" unless version.match?(/\A\d+(?:\.\d+){1,3}\z/)

    Gem::Version.new(version) > Gem::Version.new(current.fetch("version"))
  end

  def fetch(url)
    output, status = Open3.capture2("curl", "--fail", "--silent", "--show-error", "--location",
                                   "--retry", "2", "--max-time", "30", url)
    raise "Could not fetch #{url}" unless status.success?

    output
  end
end

BrowserVersionUpdate.new.run(ARGV.fetch(0, File.expand_path("..", __dir__)))
