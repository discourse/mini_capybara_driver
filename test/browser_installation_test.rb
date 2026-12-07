# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "open3"
require "rbconfig"
require "tmpdir"

class BrowserInstallationTest < Minitest::Test
  def test_path_explains_how_to_install_a_missing_browser
    Dir.mktmpdir do |directory|
      output, error, status = cli("path", directory:)

      refute status.success?
      assert_empty output
      assert_includes error, "mini_capybara_driver install chromium"
    end
  end

  def test_install_and_path_use_the_same_prebaked_shell
    Dir.mktmpdir do |directory|
      path, _, status = cli("cache-directory", directory:, shell: true)
      assert status.success?
      cache_entry = File.basename(path.strip)
      executable = File.join(directory, "image", "mini_capybara_driver", cache_entry, "chrome-headless-shell")
      write_executable(executable)

      %w[install path].each do |command|
        output, error, status = cli(
          command,
          directory:,
          shell: true,
          image_cache: File.join(directory, "image"),
        )
        assert status.success?, error
        assert_equal executable, output.strip
      end
      refute File.exist?(path.strip)
    end
  end

  def test_install_honors_the_executable_override
    Dir.mktmpdir do |directory|
      executable = File.join(directory, "custom chrome")
      write_executable(executable)
      output, error, status = cli("install", directory:, override: executable)

      assert status.success?, error
      assert_equal executable, output.strip
    end
  end

  def test_install_with_deps_uses_the_same_dependency_setup_as_install_deps
    skip "Browser package setup uses apt on Debian and Ubuntu" unless
      RbConfig::CONFIG.fetch("host_os").include?("linux") &&
        File.read("/etc/os-release").match?(/^ID="?(?:debian|ubuntu)"?$/)

    Dir.mktmpdir do |directory|
      executable = File.join(directory, "chrome")
      write_executable(executable)
      write_executable(File.join(directory, "sudo"), 'exec "$@"')
      write_executable(File.join(directory, "apt-get"), 'printf "%s\n" "$*" >> "$APT_LOG"')
      dependency_log = File.join(directory, "apt.log")
      environment = { "PATH" => "#{directory}:#{ENV.fetch("PATH")}", "APT_LOG" => dependency_log }

      output, error, status = cli("install-deps", directory:, environment:)
      assert status.success?, error
      assert_empty output
      package_commands = File.read(dependency_log)
      assert_includes package_commands, "update\ninstall -y --no-install-recommends"
      File.truncate(dependency_log, 0)

      output, error, status = cli(
        "install", directory:, override: executable, environment:, flags: ["--with-deps"]
      )
      assert status.success?, error
      assert_equal executable, output.strip
      assert_equal package_commands, File.read(dependency_log)
    end
  end

  def test_install_webkit_provisions_the_browser_driver_and_virtual_display
    skip "WebKitGTK package setup uses apt on Debian and Ubuntu" unless
      RbConfig::CONFIG.fetch("host_os").include?("linux") &&
        File.read("/etc/os-release").match?(/^ID="?(?:debian|ubuntu)"?$/)

    Dir.mktmpdir do |directory|
      write_executable(File.join(directory, "sudo"), 'exec "$@"')
      write_executable(File.join(directory, "apt-get"), 'printf "%s\n" "$*" >> "$APT_LOG"')
      dependency_log = File.join(directory, "apt.log")
      environment = { "PATH" => "#{directory}:#{ENV.fetch("PATH")}", "APT_LOG" => dependency_log }

      output, error, status = cli("install", directory:, environment:, browser: "webkit")

      assert status.success?, error
      assert_empty output
      assert_equal "update\ninstall -y --no-install-recommends webkit2gtk-driver xvfb xauth\n",
                   File.read(dependency_log)
    end
  end

  private

  def cli(command, directory:, shell: false, image_cache: nil, override: nil, environment: {}, flags: [],
          browser: "chromium")
    root = File.expand_path("..", __dir__)
    Open3.capture3(
      {
        "XDG_CACHE_HOME" => File.join(directory, "cache-home"),
        "MINI_CAPYBARA_BROWSER_CACHE" => File.join(directory, "cache"),
        "MINI_CAPYBARA_BROWSER_IMAGE_CACHE" => image_cache,
        "CHROMIUM_PATH" => override,
        "CHROMIUM_HEADLESS_SHELL_PATH" => nil,
        **environment,
      },
      RbConfig.ruby,
      "-I", File.join(root, "lib"),
      File.join(root, "exe", "mini_capybara_driver"),
      command, *flags, browser, *(["--headless-shell"] if shell),
    )
  end

  def write_executable(path, contents = "exit 0")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\n#{contents}\n")
    File.chmod(0o755, path)
  end
end
