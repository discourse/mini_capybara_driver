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
        if (event.code === "ArrowLeft" && event.shiftKey && event.isTrusted) {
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

  DRAG = <<~HTML
    <!doctype html>
    <div id="drag-source" draggable="true">Drag source</div>
    <div id="drop-target" style="margin-top: 80px; padding: 32px">Drop here</div>
    <script>
      const source = document.querySelector("#drag-source");
      const target = document.querySelector("#drop-target");
      source.addEventListener("dragstart", event => event.dataTransfer.setData("text/plain", "browser contract"));
      target.addEventListener("dragover", event => event.preventDefault());
      target.addEventListener("drop", event => {
        event.preventDefault();
        target.textContent = `Dropped ${event.dataTransfer.getData("text/plain")}`;
      });
    </script>
  HTML
  private_constant :DRAG

  READINESS = <<~HTML
    <p id="ready-result">Loading</p>
    <script>
      window.contractReadinessPending = true;
      setTimeout(() => {
        document.querySelector("#ready-result").textContent = "Ready";
        window.contractReadinessPending = false;
      }, 200);
    </script>
  HTML
  private_constant :READINESS

  HOOKS = <<~HTML
    <button type="button">Update status</button>
    <div id="settle-scroll" style="height: 60px; overflow-y: auto"><div style="height: 400px"></div></div>
    <label>Options <select multiple><option selected>Selected option</option></select></label>
    <p id="settle-result">Ready</p>
    <script>
      const action = new URLSearchParams(location.search).get("action");
      const output = document.querySelector("#settle-result");
      const route = path => `${path}?action=${action}`;
      const targets = {
        click: document.querySelector("button"),
        scroll: document.querySelector("#settle-scroll"),
        resize: window,
        change: document.querySelector("select")
      };
      let pending;
      targets[action].addEventListener(action, () => {
        output.textContent = "Updating";
        pending = fetch(route("/settle-request"))
          .then(response => response.text())
          .then(text => { output.textContent = text; });
      }, { once: true });

      window.contractSettle = async () => {
        if (!pending) return;
        await fetch(route("/settle-release"));
        await pending;
      };
    </script>
  HTML
  private_constant :HOOKS

  def initialize
    @settlement_gates = %w[click scroll resize change].to_h { |action| [action, Queue.new] }
  end

  TOUCH = <<~HTML
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <button style="width: 100px; height: 100px">Touch target</button>
    <p id="touch-result"></p>
    <script>
      document.querySelector("button").addEventListener("touchstart", event => {
        document.querySelector("#touch-result").textContent = event.isTrusted ? "Trusted touch" : "Synthetic touch";
      });
    </script>
  HTML
  private_constant :TOUCH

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
      when "/settlement-redirect"
        <<~HTML
          <script>
            window.contractSettle = () => {
              location.replace("/readiness");
              return new Promise(() => {});
            };
          </script>
        HTML
      when "/popup"
        "<title>Popup</title><h1>Popup</h1>"
      when "/slow-popup"
        sleep 0.5
        return [204, {}, []] if request.params.key?("no-content")
        "<title>Popup</title><h1>Popup</h1>"
      when "/reset-page"
        '<!doctype html><meta name="mini-capybara-reset" content="1">'
      when "/frame"
        '<h1>Frame host</h1><iframe id="contract-frame" src="/popup"></iframe>'
      when "/cookie"
        "Cookie seen: #{Rack::Utils.escape_html(request.cookies.fetch("contract", ""))}"
      when "/preload"
        '<p id="preload"></p><script>document.querySelector("#preload").textContent = window.contractPreload ?? "Missing preload"</script>'
      when "/preload-frame"
        '<iframe id="preload-frame" src="/preload"></iframe>'
      when "/status"
        return [503, { "content-type" => "text/plain" }, ["Contract unavailable"]]
      when "/drag"
        return [200, { "content-type" => "text/html" }, [DRAG]]
      when "/dialog"
        '<button onclick="alert(\'Browser contract alert\')">Open alert</button>'
      when "/readiness"
        READINESS
      when "/readiness-error"
        <<~HTML
          <script>
            Object.defineProperty(window, "contractReadinessPending", {
              get() { throw new Error("Cannot find context in the application"); }
            });
          </script>
        HTML
      when "/hooks"
        HOOKS
      when "/settle-request"
        gate = @settlement_gates.fetch(request.params.fetch("action"))
        status, text = gate.pop(timeout: 5) ? [200, "Settled"] : [504, "Settlement timed out"]
        return [status, { "content-type" => "text/plain" }, [text]]
      when "/settle-release"
        @settlement_gates.fetch(request.params.fetch("action")) << true
        return [204, {}, []]
      when "/touch"
        TOUCH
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
