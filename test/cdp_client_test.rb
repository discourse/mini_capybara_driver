# frozen_string_literal: true

require "minitest/autorun"
require "rbconfig"
require "mini_capybara_driver/cdp_client"

class CDPClientTest < Minitest::Test
  CLICK_RECOVERY_PEER = <<~'RUBY'
    require "json"

    input = IO.for_fd(3)
    output = IO.for_fd(4)
    output.sync = true
    read = -> { JSON.parse(input.readline("\0").chop) }
    reply = ->(request, body) { output.write(JSON.generate(body.merge(id: request.fetch("id"))), "\0") }

    move, press, release = Array.new(3) { read.call }
    reply.call(release, error: { message: "release rejected" })
    reply.call(move, error: { message: "move rejected" })
    reply.call(press, result: {})

    recovery = read.call
    actual = recovery.fetch("params").values_at("type", "button", "buttons", "x", "y")
    if actual == ["mouseReleased", "right", 0, 31, 47]
      reply.call(recovery, result: {})
    else
      reply.call(recovery, error: { message: "Unexpected recovery event: #{actual.inspect}" })
    end
    input.read
  RUBY
  private_constant :CLICK_RECOVERY_PEER

  def test_reset_releases_at_the_acknowledged_press_coordinates
    client = MiniCapybaraDriver::CDPClient.new(
      [RbConfig.ruby, "-e", CLICK_RECOVERY_PEER, "--"],
      browser_log: File::NULL,
      slow_motion_ms: 0,
    ) {}

    error = assert_raises(RuntimeError) do
      client.command("Driver.mouseClick", { button: "right", x: 31, y: 47 }, session: "page")
    end

    assert_includes error.message, "move rejected"
    assert_equal({}, client.command("Driver.resetMouse", {}, session: "page"))
  ensure
    client&.quit
  end
end
