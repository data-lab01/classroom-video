#!/usr/bin/env python3
# Classroom Video -- packaged by Robert Bakyayita
# Single sign-on helper for the video library (Tobira "auth callback"). Tobira forwards the person's sign-in cookie
# from oauth2-proxy; this helper asks oauth2-proxy who that is and answers with the user and their roles.
# Listens on localhost:3091 inside the Opencast/Tobira network namespace only.
import base64, json, os, re, urllib.request, urllib.error
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PROXY = os.environ.get("OAUTH2_PROXY_URL", "http://oauth2-proxy:4180")
LECTURER_ROLES = {r.strip().lower() for r in os.environ.get("SSO_LECTURER_ROLES", "lecturer,staff").split(",") if r.strip()}
ADMIN_ROLES = {r.strip().lower() for r in os.environ.get("SSO_ADMIN_ROLES", "video-admin").split(",") if r.strip()}


def jwt_payload(token):
    try:
        part = token.split(".")[1]
        return json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))
    except Exception:
        return {}


def lookup(cookie):
    req = urllib.request.Request(PROXY + "/oauth2/auth", headers={"Cookie": cookie})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            h = r.headers
    except urllib.error.HTTPError:
        return None
    user = h.get("X-Auth-Request-Preferred-Username") or h.get("X-Auth-Request-User")
    if not user:
        return None
    claims = jwt_payload(h.get("X-Auth-Request-Access-Token", ""))
    roles = set(g.strip() for g in (h.get("X-Auth-Request-Groups") or "").split(",") if g.strip())
    roles |= set(claims.get("roles") or []) | set((claims.get("realm_access") or {}).get("roles") or [])
    low = {r.lower() for r in roles}
    oc_roles = ["ROLE_ANONYMOUS", "ROLE_USER", "ROLE_SSO_USER"]
    if low & LECTURER_ROLES:
        oc_roles += ["ROLE_LECTURER", "ROLE_STUDIO", "ROLE_UI_EVENTS_EDITOR_VIEW", "ROLE_UI_EVENTS_EDITOR_EDIT"]
    else:
        oc_roles += ["ROLE_STUDENT"]
    if low & ADMIN_ROLES:
        oc_roles += ["ROLE_ADMIN"]
    user_role = "ROLE_USER_" + re.sub(r"[^A-Z0-9]", "_", user.upper())
    return {
        "outcome": "user",
        "username": user,
        "displayName": claims.get("name") or user,
        "email": h.get("X-Auth-Request-Email") or claims.get("email"),
        "userRole": user_role,
        "roles": sorted(set(oc_roles + [user_role])),
    }


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        cookie = self.headers.get("Cookie", "")
        res = lookup(cookie) if "_oauth2_proxy" in cookie else None
        body = json.dumps(res or {"outcome": "no-user"}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    print("tobira-auth: single sign-on helper listening on localhost:3091", flush=True)
    ThreadingHTTPServer(("127.0.0.1", 3091), H).serve_forever()
