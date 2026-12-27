#!/usr/bin/env python3
"""Run the checked benchmarks and serve a film of the results on loopback."""

import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from urllib.parse import urlsplit

from runtimes import ROOT

PUBLIC = ROOT / "site/public"
PREFIX = "/blood-ruby/"
FILES = {
    "live.html": "text/html; charset=utf-8",
    "reel.js": "text/javascript; charset=utf-8",
    "webm.js": "text/javascript; charset=utf-8",
    "live.css": "text/css; charset=utf-8",
    "cut.js": "text/javascript; charset=utf-8",
    "optics.js": "text/javascript; charset=utf-8",
    "favicon.svg": "image/svg+xml",
    "mark.svg": "image/svg+xml",
    "fonts/Anton-Regular.ttf": "font/ttf",
    "fonts/IBMPlexMono-Medium.ttf": "font/ttf",
}


def serve(snapshot, port, command):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if self.headers.get("Host") != f"127.0.0.1:{self.server.server_port}":
                return self.send_error(400)
            path = urlsplit(self.path).path
            if not path.startswith(PREFIX):
                return self.send_error(404)
            path = path.removeprefix(PREFIX)
            if path == "stream.json":
                if process.poll() not in (None, 0):
                    return self.send_error(503, "Benchmark failed")
                if not snapshot.is_file():
                    self.send_response(204)
                    self.send_header("Cache-Control", "no-store")
                    self.end_headers()
                    return
                data, kind = snapshot.read_bytes(), "application/json"
            elif path in FILES:
                data, kind = (PUBLIC / path).read_bytes(), FILES[path]
            else:
                return self.send_error(404)
            self.send_response(200)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Content-Security-Policy",
                             "default-src 'self'; frame-ancestors 'none'; object-src 'none'")
            self.end_headers()
            self.wfile.write(data)

    with ThreadingHTTPServer(("127.0.0.1", port), Handler) as server:
        process = subprocess.Popen(command, cwd=ROOT)
        print(f"http://127.0.0.1:{server.server_port}{PREFIX}live.html#live", flush=True)
        print("The player follows this run only. Press Ctrl+C to stop serving.", flush=True)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            status = process.wait()
            if status:
                return status
            if not snapshot.is_file():
                return 1
            print("Timing complete. The final replay remains available.", flush=True)
            thread.join()
        except KeyboardInterrupt:
            if process.poll() is None:
                process.terminate()
                process.wait()
        finally:
            server.shutdown()
            thread.join()


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     epilog="Extra options like --runs, --repeat and --cpu go to benchmark.py.")
    parser.add_argument("--port", type=int, default=0, help="loopback port, default automatic")
    args, options = parser.parse_known_args()
    if "--verify-only" in options:
        parser.error("use tools/benchmark.py --verify-only for a run without timings")
    if not 0 <= args.port <= 65535:
        parser.error("choose a valid port")
    with tempfile.TemporaryDirectory(prefix="blood-ruby-live-") as temp:
        snapshot = Path(temp) / "stream.json"
        command = [sys.executable, str(ROOT / "tools/benchmark.py"), "--rss-runs", "0",
                   *options, "--live-output", str(snapshot)]
        return serve(snapshot, args.port, command)


if __name__ == "__main__":
    sys.exit(main())
