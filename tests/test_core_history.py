from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
requests = []

# entries a page makes itself: going to one of them is an event and no load, the entry of another page is a load
ONE = """<!doctype html><title>one</title><script>
addEventListener('pageshow', function() { new Image().src = '/said?one-shown' });
if (!sessionStorage.left) { sessionStorage.left = 1; setTimeout(function() { location.href = '/two' }, 300); }
</script>"""
TWO = """<!doctype html><title>two</title><p id=place style='margin-top:900px'>place</p><script>
var lines = [], steps = [];
function say(text) { new Image().src = '/said?' + encodeURIComponent(text) }
function state(name) { say(name + ' ' + location.pathname + location.search + location.hash + ' state=' + JSON.stringify(history.state) + ' length=' + history.length) }
addEventListener('popstate', function(e) { state('pop'); next() });
function next() { var step = steps.shift(); if (step) setTimeout(step, 100) }
addEventListener('load', function() { setTimeout(run, 200) });
function run() {
    state('load');
    history.pushState({ n: 1 }, '', '?a'); state('push');
    history.pushState({ n: 2 }, '', '?b'); state('push');
    history.replaceState({ n: 3 }, '', '?c'); state('replace');
    location.hash = 'place'; state('hash');
    steps = [
        function() { history.back() },
        function() { history.go(-2) },
        function() { history.forward() },
        function() { history.pushState(null, '', '?d'); state('push'); history.back() },
        function() { history.go(-2) }
    ];
    next();
}
</script>"""


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *arguments):
        pass

    def do_GET(self):
        requests.append(unquote(self.path))
        page = {"/one": ONE, "/two": TWO}.get(self.path.split("?")[0], "")
        body = page.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8" if page else "image/gif")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def main():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        with tempfile.TemporaryDirectory(prefix="yozora-history-") as directory:
            environment = dict(os.environ, YOZORA_RENDER_ACTIONS="wait:5000")
            result = subprocess.run([sys.argv[1], str(ROOT / "app/fonts"), str(ROOT / "app/ca-bundle.crt"),
                                     f"http://127.0.0.1:{server.server_address[1]}/one", str(Path(directory) / "page.png"), "320", "480"],
                                    capture_output=True, text=True, timeout=90, env=environment)
        assert result.returncode == 0, result.stderr
    finally:
        server.shutdown()
    said = [line[6:] for line in requests if line.startswith("/said?")]
    assert sorted(said) == sorted([
        "one-shown",
        "load /two state=null length=2",
        'push /two?a state={"n":1} length=3',
        'push /two?b state={"n":2} length=4',
        'replace /two?c state={"n":3} length=4',
        "hash /two?c#place state=null length=5",
        "pop /two?c#place state=null length=5",
        'pop /two?c state={"n":3} length=5',
        "pop /two state=null length=5",
        'pop /two?a state={"n":1} length=5',
        "push /two?d state=null length=4",
        'pop /two?a state={"n":1} length=4',
        "one-shown",
    ]), "\n".join(requests)
    assert [line for line in requests if line.startswith("/two")] == ["/two"], requests
    print("history: entries of a page, going through them without a load and leaving to another page passed")


main()
