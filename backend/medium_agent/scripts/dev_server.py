#!/usr/bin/env python3
"""Run the Medium agent API locally. State is stored on disk instead of S3/Secrets Manager.

Bedrock calls are real (they cost money and need AWS credentials); everything else is local.
The same budget limits apply. Binds to 127.0.0.1 only.

    python scripts/dev_server.py            # http://127.0.0.1:8787
Auth: send header  x-api-key: $LOCAL_API_KEY  (default "dev-key").
"""
import base64
import json
import mimetypes
import os
import sys
import threading
import traceback
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, unquote, urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "src"))

from _env import ROOT, load_env  # noqa: E402

load_env()
PORT = int(os.environ.get("DEV_PORT", "8787"))
os.environ["LOCAL_DATA_DIR"] = os.environ.get("LOCAL_DATA_DIR") or str(ROOT / ".local")
os.environ["LOCAL_BASE_URL"] = f"http://127.0.0.1:{PORT}"
os.environ.setdefault("AWS_REGION", "us-west-2")
os.makedirs(os.environ["LOCAL_DATA_DIR"], exist_ok=True)

from medium_agent import store  # noqa: E402
from medium_agent.handlers import api, worker  # noqa: E402

ALLOWED_ORIGIN = os.environ.get("ALLOWED_ORIGIN", "http://localhost:8080")
MAX_BODY = 1_000_000


def _run_worker(payload: dict) -> None:
    def job():
        try:
            worker.handler(payload, None)
        except Exception:
            traceback.print_exc()
    threading.Thread(target=job, daemon=True).start()


api._invoke_worker = _run_worker   # Lambda async invoke -> background thread


class Handler(BaseHTTPRequestHandler):
    def _cors(self):
        origin = self.headers.get("Origin", "")
        # Allow the configured site origin and any localhost port (Flutter picks its own in some setups).
        if origin == ALLOWED_ORIGIN or urlsplit(origin).hostname in ("localhost", "127.0.0.1"):
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
        self.send_header("Access-Control-Allow-Headers", "content-type, x-api-key")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")

    def _send(self, status: int, body: bytes, ctype: str = "application/json", headers: dict = None):
        self.send_response(status)
        self._cors()
        self.send_header("Content-Type", ctype)
        for k, v in (headers or {}).items():
            if k.lower() not in ("content-type", "content-length"):
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def do_GET(self):
        path = urlsplit(self.path).path
        if path == "/healthz":
            return self._send(200, b'{"ok": true}')
        if path.startswith("/files/"):   # local stand-in for S3 presigned image URLs
            try:
                with open(store.local_path(unquote(path[len("/files/"):])), "rb") as f:
                    data = f.read()
            except (OSError, ValueError):
                return self._send(404, b'{"error": "Not found"}')
            return self._send(200, data, mimetypes.guess_type(path)[0] or "application/octet-stream")
        self._dispatch("GET")

    def do_POST(self):
        self._dispatch("POST")

    def _dispatch(self, method: str):
        parts = urlsplit(self.path)
        length = int(self.headers.get("Content-Length") or 0)
        if length > MAX_BODY:
            return self._send(413, b'{"error": "Body too large"}')
        event = {
            "headers": {k.lower(): v for k, v in self.headers.items()},
            "requestContext": {"http": {"method": method, "path": parts.path}, "domainName": self.headers.get("Host")},
            "queryStringParameters": dict(parse_qsl(parts.query)),
            "body": self.rfile.read(length).decode() if length else "",
        }
        res = api.handler(event, None)
        body = base64.b64decode(res["body"]) if res.get("isBase64Encoded") else res["body"].encode()
        headers = res.get("headers") or {}
        ctype = next((v for k, v in headers.items() if k.lower() == "content-type"), "application/json")
        self._send(res["statusCode"], body, ctype, headers)

    def log_message(self, fmt, *args):
        sys.stderr.write(f"[api] {self.address_string()} {fmt % args}\n")


if __name__ == "__main__":
    print(f"Medium agent API on http://127.0.0.1:{PORT}  (data: {os.environ['LOCAL_DATA_DIR']})")
    print(f"x-api-key: {os.environ.get('LOCAL_API_KEY', 'dev-key')}   CORS origin: {ALLOWED_ORIGIN}")
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
