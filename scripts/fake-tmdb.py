#!/usr/bin/env python3
"""A TMDB stand-in. Only the key "goodkey" is good.

    scripts/fake-tmdb.py PORT
    scripts/fake-tmdb.py PORT IMAGES [--delay MS]   also IMAGES/<name> as /t/p/<size>/<name>, else IMAGES/any.jpg
"""

import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

IMAGES = None
DELAY = 0.0


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        parts = url.path.split("/")
        if url.path == "/3/authentication":
            ok = parse_qs(url.query).get("api_key") == ["goodkey"]
            self.reply(200 if ok else 401, b'{"success":true}' if ok else b'{"success":false}', "application/json")
        elif IMAGES and len(parts) == 5 and parts[1:3] == ["t", "p"]:
            time.sleep(DELAY)
            name = os.path.basename(parts[4])
            path = os.path.join(IMAGES, name)
            if not os.path.isfile(path):
                path = os.path.join(IMAGES, "any.jpg")
            if os.path.isfile(path):
                with open(path, "rb") as f:
                    self.reply(200, f.read(), "image/jpeg")
            else:
                self.reply(404, b"{}", "application/json")
        else:
            self.reply(404, b"{}", "application/json")

    def reply(self, code, body, kind):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    if len(sys.argv) > 2:
        IMAGES = sys.argv[2]
    if "--delay" in sys.argv:
        DELAY = int(sys.argv[sys.argv.index("--delay") + 1]) / 1000
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
