#!/usr/bin/env python3
# Classroom Video -- packaged by Robert Bakyayita
# Gives every series (course) its own page under "Courses" in the video library, so its videos can be found by
# browsing and search without anyone editing pages by hand. Checks Opencast once a minute.
# Runs in the Opencast/Tobira network namespace: Opencast on localhost:8080, the library on localhost:3080.
import base64, json, os, re, sys, time, unicodedata, urllib.error, urllib.request

OC = "http://localhost:8080"
LIB = "http://localhost:3080/graphql"
AUTH = "Basic " + base64.b64encode(f"{os.environ.get('ADMIN_USER', 'admin')}:{os.environ['ADMIN_PASSWORD']}".encode()).decode()
KEY = os.environ["LIBRARY_TRUSTED_KEY"]
PARENT = "/" + os.environ.get("COURSE_PAGES_PATH", "courses").strip("/")
STATE = os.environ.get("COURSE_PAGES_STATE", "/etc/tobira/course-pages.json")
log = lambda *a: print("course-pages:", *a, flush=True)


def http(url, data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers=headers or {})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode() or "null")


def all_series():
    out, off = [], 0
    while True:
        rows = http(f"{OC}/api/series?limit=100&offset={off}&sort=created:ASC", headers={"Authorization": AUTH})
        out += rows
        if len(rows) < 100:
            return out
        off += 100


def slug(title, taken):
    s = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode().lower()
    s = re.sub(r"[^a-z0-9]+", "-", s).strip("-")[:48].strip("-") or "course"
    base, n = s, 2
    while s in taken:
        s, n = f"{base}-{n}", n + 1
    return s


def gql(q, variables):
    body = json.dumps({"query": q, "variables": variables}).encode()
    res = http(LIB, body, {"Content-Type": "application/json", "x-tobira-trusted-external-key": KEY})
    if res.get("errors"):
        raise RuntimeError(res["errors"][0].get("message", res["errors"]))
    return res["data"]


def mount(oc_id, title, segment):
    # The library usually knows the series already (it syncs from Opencast every few seconds): make the page, then
    # put the series on it. The parent "Courses" page is made too if someone deleted it.
    lineage = [{"name": PARENT.strip("/").replace("-", " ").title(), "pathSegment": p} for p in PARENT.strip("/").split("/")]
    lineage.append({"name": title, "pathSegment": segment})
    try:
        gql("mutation($r: [RealmLineageComponent!]!) { createRealmLineage(realms: $r) { numCreated } }", {"r": lineage})
        target = f"{PARENT}/{segment}"
        return gql("mutation($s: String!, $t: String!) { addSeriesMountPoint(seriesOcId: $s, targetPath: $t) { path } }",
                   {"s": oc_id, "t": target})["addSeriesMountPoint"]["path"]
    except RuntimeError as e:
        if "series" not in str(e).lower() or "not" not in str(e).lower():
            raise
    # Not synced yet: announce and place it in one step
    return gql("""mutation($s: NewSeries!, $p: String!, $r: [RealmSpecifier!]!) {
                    mountSeries(series: $s, parentRealmPath: $p, newRealms: $r) { path } }""",
               {"s": {"opencastId": oc_id, "title": title}, "p": PARENT, "r": [{"pathSegment": segment}]})["mountSeries"]["path"]


def main():
    if os.environ.get("COURSE_PAGES", "auto") != "auto":
        log("off (COURSE_PAGES is not 'auto'); sleeping")
        while True:
            time.sleep(3600)
    try:
        state = json.load(open(STATE))
    except Exception:
        state = {}
    log(f"giving each series a page under {PARENT}")
    while True:
        delay = 60
        try:
            changed = False
            for s in all_series():
                sid, title = s["identifier"], (s.get("title") or "Course").strip()
                if sid in state:
                    continue
                seg = slug(title, set(state.values()))
                try:
                    path = mount(sid, title, seg)
                    log(f"page {path} created for '{title}'")
                    state[sid] = seg
                except Exception as e:
                    msg = str(e)
                    if "already" in msg.lower() or "exists" in msg.lower():
                        state[sid] = seg       # someone made this page by hand: leave it alone
                    else:
                        log(f"could not create a page for '{title}': {msg}")
                        continue
                changed = True
            if changed:
                tmp = STATE + ".tmp"
                json.dump(state, open(tmp, "w"))
                os.replace(tmp, STATE)
        except (urllib.error.URLError, ConnectionError, TimeoutError) as e:
            log(f"waiting for Opencast and the library ({e})")
            delay = 10
        except Exception as e:
            log(f"error: {e}")
        time.sleep(delay)


if __name__ == "__main__":
    sys.exit(main())
