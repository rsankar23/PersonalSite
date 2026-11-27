#!/usr/bin/env python3
"""One-time LinkedIn OAuth (authorization-code flow) that stores the token in the agent's secret.

Prereqs: a LinkedIn developer app with the "Share on LinkedIn" and "Sign In with LinkedIn using OpenID Connect"
products, and http://localhost:8765/callback listed as an authorized redirect URL.

    # set LINKEDIN_CLIENT_ID / LINKEDIN_CLIENT_SECRET in .env, then:
    python scripts/linkedin_auth.py

Tokens last about 60 days and self-serve apps get no refresh token, so re-run this when sharing returns 401.
"""
import argparse
import json
import os
import secrets as pysecrets
import sys
import urllib.parse
import urllib.request
import webbrowser
from http.server import BaseHTTPRequestHandler, HTTPServer

import boto3

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _env import load_env  # noqa: E402

load_env()

PORT = 8765
REDIRECT = f"http://localhost:{PORT}/callback"
SCOPES = "openid profile w_member_social"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--secret-arn", default=os.environ.get("SECRET_ARN"),
                    help="defaults to the stack's SecretArn output")
    ap.add_argument("--region", default=os.environ.get("AWS_REGION", "us-west-2"))
    ap.add_argument("--local", action="store_true", help="save the token for scripts/dev_server.py instead of AWS")
    args = ap.parse_args()
    if not args.secret_arn and not args.local:
        cf = boto3.client("cloudformation", region_name=args.region)
        outs = cf.describe_stacks(StackName=os.environ.get("STACK_NAME", "medium-agent"))["Stacks"][0]["Outputs"]
        args.secret_arn = next(o["OutputValue"] for o in outs if o["OutputKey"] == "SecretArn")
    cid, csec = os.environ.get("LINKEDIN_CLIENT_ID"), os.environ.get("LINKEDIN_CLIENT_SECRET")
    if not cid or not csec:
        sys.exit("Set LINKEDIN_CLIENT_ID and LINKEDIN_CLIENT_SECRET.")

    state, result = pysecrets.token_urlsafe(24), {}

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)
            if q.get("state", [""])[0] != state or "code" not in q:
                self.send_response(400); self.end_headers(); self.wfile.write(b"Invalid state or missing code.")
                result["error"] = q.get("error_description", ["state mismatch"])[0]
                return
            result["code"] = q["code"][0]
            self.send_response(200); self.end_headers()
            self.wfile.write(b"LinkedIn connected. You can close this tab.")

        def log_message(self, *a):
            pass

    url = "https://www.linkedin.com/oauth/v2/authorization?" + urllib.parse.urlencode({
        "response_type": "code", "client_id": cid, "redirect_uri": REDIRECT, "state": state, "scope": SCOPES})
    print("Opening browser to authorize...\n", url)
    webbrowser.open(url)
    server = HTTPServer(("127.0.0.1", PORT), Handler)
    while not result:
        server.handle_request()
    if "error" in result:
        sys.exit(f"Authorization failed: {result['error']}")

    data = urllib.parse.urlencode({
        "grant_type": "authorization_code", "code": result["code"], "redirect_uri": REDIRECT,
        "client_id": cid, "client_secret": csec}).encode()
    tok = json.load(urllib.request.urlopen(urllib.request.Request(
        "https://www.linkedin.com/oauth/v2/accessToken", data=data)))
    info = json.load(urllib.request.urlopen(urllib.request.Request(
        "https://api.linkedin.com/v2/userinfo", headers={"Authorization": f"Bearer {tok['access_token']}"})))

    if args.local:
        from _env import ROOT
        path = os.path.join(os.environ.get("LOCAL_DATA_DIR") or str(ROOT / ".local"), "secrets.json")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        saved = json.load(open(path)) if os.path.exists(path) else {}
        saved.update(linkedin_access_token=tok["access_token"], linkedin_person_urn=f"urn:li:person:{info['sub']}")
        with open(path, "w") as f:
            json.dump(saved, f)
        os.chmod(path, 0o600)
        print(f"Stored token for {info.get('name')} in {path}")
        return
    sm = boto3.client("secretsmanager", region_name=args.region)
    current = json.loads(sm.get_secret_value(SecretId=args.secret_arn)["SecretString"] or "{}")
    current.update(linkedin_access_token=tok["access_token"], linkedin_person_urn=f"urn:li:person:{info['sub']}")
    sm.put_secret_value(SecretId=args.secret_arn, SecretString=json.dumps(current))
    print(f"Stored token for {info.get('name')} (expires in ~{tok.get('expires_in', 0) // 86400} days).")


if __name__ == "__main__":
    main()
