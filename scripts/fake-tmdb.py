#!/usr/bin/env python3
"""A TMDB stand-in for trying the app by script.

    scripts/fake-tmdb.py PORT                       /3/authentication: 200 for the key "goodkey", 401 for any other; 404 elsewhere.
    scripts/fake-tmdb.py PORT IMAGES [--delay MS]   also /t/p/<size>/<name>: IMAGES/<name>, or IMAGES/any.jpg when there is
                                                    none, after MS milliseconds (KINAZALA_TMDB_IMAGE_BASE=http://127.0.0.1:PORT/t/p)

scripts/setup-shots.sh points the app at it with KINAZALA_TMDB_BASE.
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
