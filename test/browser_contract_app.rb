require "rack"

class BrowserContractApp
  HOME = <<~HTML
    <title>Browser contract</title>
    <h1 id="contract">Browser contract</h1>
    <p hidden>Hidden note</p>
    <form id="profile" action="/profile" method="post">
      <label>Name <input name="name"></label>
      <label><input type="checkbox" name="updates" value="yes"> Send updates</label>
      <label>Color
        <select name="color">
          <option value="red">Red</option>
          <option value="blue">Blue</option>
        </select>
      </label>
      <button>Save profile</button>
    </form>
    <form action="/upload" method="post" enctype="multipart/form-data">
      <label>Attachment <input name="attachment" type="file"></label>
      <button>Upload</button>
    </form>
    <a href="/compose">Compose</a>
    <a href="/popup" target="_blank">Open popup</a>
    <a href="/download" download>Download notes</a>
  HTML
  private_constant :HOME

  COMPOSE = <<~HTML
    <title>Compose</title>
    <h1>Compose</h1>
    <label>Message <input id="message"></label>
    <button type="button" id="send">Send</button>
    <p id="receipt"></p>
    <script>
      const field = document.querySelector("#message");
      const receipt = document.querySelector("#receipt");
      let trustedShortcut = false;

      field.addEventListener("keydown", (event) => {
        if (event.key === "ArrowLeft" && event.shiftKey && event.isTrusted) {
          trustedShortcut = true;
        }
      });

      document.querySelector("#send").addEventListener("click", (event) => {
        setTimeout(() => {
          receipt.textContent = `${field.value} | key=${trustedShortcut} | click=${event.isTrusted}`;
        }, 50);
      });
    </script>
  HTML
  private_constant :COMPOSE

  def call(env)
    request = Rack::Request.new(env)
    body =
      case request.path_info
      when "/"
        HOME
      when "/compose"
        COMPOSE
      when "/http-redirect"
        return [302, { "location" => "/compose", "content-type" => "text/plain" }, ["Redirecting"]]
      when "/client-redirect"
        '<script>location.replace("/popup")</script>'
      when "/popup"
        "<title>Popup</title><h1>Popup</h1>"
      when "/profile"
        Rack::Utils.escape_html(request.params.values_at("name", "updates", "color").join(" / "))
      when "/upload"
        attachment = request.params.fetch("attachment")
        Rack::Utils.escape_html("#{attachment.fetch(:filename)}: #{attachment.fetch(:tempfile).read}")
      when "/download"
        headers = {
          "content-type" => "text/plain",
          "content-disposition" => 'attachment; filename="notes.txt"',
        }
        return [200, headers, ["Notes from the browser contract"]]
      when "/route-probe"
        "Response from the Rack app"
      else
        return [404, { "content-type" => "text/plain" }, ["Not found"]]
      end

    [200, { "content-type" => "text/html; charset=utf-8" }, ["<!doctype html>#{body}"]]
  end
end
