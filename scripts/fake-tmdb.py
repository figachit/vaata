#!/usr/bin/env python3
"""A TMDB stand-in for trying the setup by script: scripts/setup-shots.sh points the app at it with KINAZALA_TMDB_BASE.

    scripts/fake-tmdb.py PORT      answers /3/authentication: 200 for the key "goodkey", 401 for any other; 404 elsewhere.
"""

import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/3/authentication":
            ok = parse_qs(url.query).get("api_key") == ["goodkey"]
            self.send_response(200 if ok else 401)
            body = b'{"success":true}' if ok else b'{"success":false}'
        else:
            self.send_response(404)
            body = b"{}"
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
