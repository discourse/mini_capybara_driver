# frozen_string_literal: true

require "digest"

module MiniCapybaraDriver
  module BrowserDownload
    class Error < StandardError
    end

    def self.fetch(url:, destination:, sha256:)
      system("curl", "--fail", "--location", "--retry", "3", "--silent", "--show-error",
             "--output", destination, url, exception: true)
      return if Digest::SHA256.file(destination).hexdigest == sha256

      raise Error, "Browser download did not match its SHA256 checksum: #{url}"
    rescue RuntimeError, SystemCallError => error
      raise Error, "Browser download failed: #{error.message}"
    end
  end
end
