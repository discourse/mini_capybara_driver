# frozen_string_literal: true

require_relative "web_driver"

module MiniCapybaraDriver
  class WebKitDriver < WebDriver
    private

    def browser_name = "WebKitGTK"

    def native_file_selection? = false

    def browser_capabilities
      capabilities = { browserName: "MiniBrowser" }
      if @browser_path
        capabilities["webkitgtk:browserOptions"] = { binary: @browser_path, args: ["--automation"] }
      end
      capabilities
    end

    def build_connection
      environment = @headless && !@endpoint ? virtual_display : {}
      WebDriverConnection.new(
        @endpoint,
        executable_path: @driver_path || "WebKitWebDriver",
        bind_host: "127.0.0.1",
        environment:,
      )
    end

    def virtual_display
      start_virtual_display
    rescue BrowserTimeout
      start_virtual_display
    end

    def start_virtual_display
      reader, writer = IO.pipe
      @display_pid =
        Process.spawn(
          "Xvfb",
          "-displayfd",
          writer.fileno.to_s,
          "-screen",
          "0",
          "1920x1600x24",
          "-nolisten",
          "tcp",
          writer.fileno => writer,
          :in => File::NULL,
          :out => File::NULL,
          :err => File::NULL,
        )
      writer.close
      unless IO.select([reader], nil, nil, 10)
        raise BrowserTimeout, "Xvfb timed out starting a WebKitGTK display"
      end
      display = reader.gets&.chomp
      unless display&.match?(/\A\d+\z/)
        raise BrowserError, "Xvfb did not start a WebKitGTK display"
      end

      { "DISPLAY" => ":#{display}", "GDK_BACKEND" => "x11" }
    rescue Errno::ENOENT
      raise BrowserError, "Headless WebKitGTK requires Xvfb"
    rescue StandardError
      stop_virtual_display
      raise
    ensure
      reader&.close
      writer&.close unless writer&.closed?
    end

    def disconnect
      super
    ensure
      stop_virtual_display
    end

    def stop_virtual_display
      return unless @display_pid

      Process.kill("TERM", @display_pid)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 2
      until Process.waitpid(@display_pid, Process::WNOHANG)
        if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          Process.kill("KILL", @display_pid)
          Process.waitpid(@display_pid)
          break
        end
        sleep 0.05
      end
    rescue Errno::ESRCH, Errno::ECHILD
      nil
    ensure
      @display_pid = nil
    end
  end
end
