"""Nachgebauter Google-Drive- und OAuth-Server fuer Tests (nur Standardbibliothek).

Bildet genau die Aufrufe nach, die AsynkRPG benutzt, mit denselben Regeln wie
Google: Schreiben nur mit gueltigem Token und nur eigene Dateien (drive.file),
Lesen fremder Dateien nur mit API-Key und nur, wenn "jeder mit Link" freigegeben.
Geraete-Anmeldung: der erste Token-Abruf liefert authorization_pending, der
zweite ist "freigegeben". Access-Tokens laufen nach 65 s ab (Refresh wird so
im Test benutzt).

Aufruf: python tests/fake_google.py <port>   (Strg+C beendet)
"""
import json
import secrets
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

API_KEY = "test-api-key"
CLIENT_ID = "test-client.apps.googleusercontent.com"
CLIENT_SECRET = "test-secret"
TOKEN_LIFETIME = 65

files = {}      # id -> {"owner", "content", "version", "public"}
devices = {}    # device_code -> {"polls", "user"}
tokens = {}     # access token -> (user, ablauf)
refresh = {}    # refresh token -> user
stats = {"requests": 0, "refreshes": 0}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, code, data):
        body = json.dumps(data).encode() if not isinstance(data, (bytes, str)) else (
            data.encode() if isinstance(data, str) else data)
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        n = int(self.headers.get("Content-Length", 0))
        return self.rfile.read(n).decode("utf-8") if n else ""

    def _user(self):
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            return None
        t = tokens.get(auth[7:])
        if not t or t[1] < time.time():
            return None
        return t[0]

    def _err(self, code, msg):
        self._send(code, {"error": {"code": code, "message": msg}})

    def do_GET(self):
        stats["requests"] += 1
        u = urlparse(self.path)
        q = parse_qs(u.query)
        if u.path == "/stats":
            return self._send(200, {"files": len(files), **stats})
        if not u.path.startswith("/drive/v3/files/"):
            return self._err(404, "not found")
        fid = u.path.split("/")[-1]
        if q.get("key", [""])[0] != API_KEY:
            return self._err(400, "API key not valid")
        f = files.get(fid)
        if not f or not f["public"]:
            return self._err(404, "File not found: " + fid)
        if q.get("alt", [""])[0] == "media":
            return self._send(200, f["content"])
        return self._send(200, {"version": str(f["version"]), "modifiedTime": "x"})

    def do_POST(self):
        stats["requests"] += 1
        u = urlparse(self.path)
        body = self._body()
        if u.path == "/device/code":
            form = parse_qs(body)
            if form.get("client_id", [""])[0] != CLIENT_ID:
                return self._send(401, {"error": "invalid_client", "error_description": "The OAuth client was not found."})
            if "drive.file" not in form.get("scope", [""])[0]:
                return self._send(400, {"error": "invalid_scope"})
            dc = secrets.token_hex(8)
            devices[dc] = {"polls": 0, "user": "user-" + secrets.token_hex(3)}
            return self._send(200, {"device_code": dc, "user_code": "ABCD-EFGH",
                                    "verification_url": "https://www.google.com/device",
                                    "expires_in": 120, "interval": 1})
        if u.path == "/token":
            form = {k: v[0] for k, v in parse_qs(body).items()}
            if form.get("client_id") != CLIENT_ID or form.get("client_secret") != CLIENT_SECRET:
                return self._send(401, {"error": "invalid_client"})
            if form.get("grant_type") == "urn:ietf:params:oauth:grant-type:device_code":
                d = devices.get(form.get("device_code"))
                if not d:
                    return self._send(400, {"error": "expired_token"})
                d["polls"] += 1
                if d["polls"] < 2:
                    return self._send(428, {"error": "authorization_pending"})
                rt = secrets.token_hex(12)
                refresh[rt] = d["user"]
                return self._send(200, self._new_access(d["user"]) | {"refresh_token": rt})
            if form.get("grant_type") == "refresh_token":
                user = refresh.get(form.get("refresh_token"))
                if not user:
                    return self._send(400, {"error": "invalid_grant"})
                stats["refreshes"] += 1
                return self._send(200, self._new_access(user))
            return self._send(400, {"error": "unsupported_grant_type"})
        if u.path == "/upload/drive/v3/files":
            user = self._user()
            if not user:
                return self._err(401, "Invalid Credentials")
            boundary = self.headers.get("Content-Type", "").split("boundary=")[-1]
            parts = [p for p in body.split("--" + boundary) if p.strip() not in ("", "--")]
            if len(parts) < 2:
                return self._err(400, "bad multipart")
            meta = json.loads(parts[0].split("\r\n\r\n", 1)[1])
            content = parts[1].split("\r\n\r\n", 1)[1].rstrip("\r\n")
            json.loads(content)
            fid = "1" + secrets.token_urlsafe(24)
            files[fid] = {"owner": user, "content": content, "version": 1, "public": False, "name": meta.get("name")}
            return self._send(200, {"id": fid})
        if u.path.startswith("/drive/v3/files/") and u.path.endswith("/permissions"):
            user = self._user()
            fid = u.path.split("/")[-2]
            f = files.get(fid)
            if not user:
                return self._err(401, "Invalid Credentials")
            if not f or f["owner"] != user:
                return self._err(404, "File not found")
            perm = json.loads(body)
            if perm.get("type") == "anyone" and perm.get("role") == "reader":
                f["public"] = True
            return self._send(200, {"id": "anyoneWithLink"})
        return self._err(404, "not found")

    def do_PATCH(self):
        stats["requests"] += 1
        u = urlparse(self.path)
        user = self._user()
        if not user:
            return self._err(401, "Invalid Credentials")
        fid = u.path.split("/")[-1]
        f = files.get(fid)
        # drive.file: nur selbst angelegte Dateien
        if not f or f["owner"] != user:
            return self._err(404, "File not found")
        body = self._body()
        json.loads(body)
        f["content"] = body
        f["version"] += 1
        return self._send(200, {"id": fid, "version": str(f["version"])})

    @staticmethod
    def _new_access(user):
        at = secrets.token_hex(12)
        tokens[at] = (user, time.time() + TOKEN_LIFETIME)
        return {"access_token": at, "expires_in": TOKEN_LIFETIME, "token_type": "Bearer", "scope": "drive.file"}


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 47300
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
