"""Ask the Rust and the Blood servers the same questions and compare the answers.

    python3 tools/compare.py DIR

DIR holds `oracle/v.sock` (the Rust one) and `blood/v.sock` (this one), both started
with `vigia serve --no-scheduler`, each server on its own copy of the same state.db.
"""
import http.client, json, os, socket, sys, time

class Unix(http.client.HTTPConnection):
    def __init__(self, path): super().__init__("v"); self.path = path
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.settimeout(60); self.sock.connect(self.path)

def ask(path, route):
    c = Unix(path); t = time.perf_counter(); c.request("GET", route); r = c.getresponse(); body = r.read()
    return r.status, r.getheader("content-type"), body, (time.perf_counter() - t) * 1000

def differences(a, b, at=""):
    if type(a) != type(b): yield f"{at}: {a!r:.80} != {b!r:.80}"
    elif isinstance(a, dict):
        for k in a.keys() | b.keys():
            if k not in a or k not in b: yield f"{at}.{k}: only in {'blood' if k in b else 'rust'}"
            else: yield from differences(a[k], b[k], f"{at}.{k}")
    elif isinstance(a, list):
        if len(a) != len(b): yield f"{at}: {len(a)} items != {len(b)}"
        for i, (x, y) in enumerate(zip(a, b)): yield from differences(x, y, f"{at}[{i}]")
    elif a != b: yield f"{at}: {a!r:.80} != {b!r:.80}"

os.chdir(sys.argv[1]); rust, blood = "oracle/v.sock", "blood/v.sock"
keys = [i["key"] for i in json.loads(ask(rust, "/inventory")[2])["items"]]
routes = ["/health", "/inventory", "/findings", "/findings?actionable=true", "/findings?actionable=false",
          "/runs", "/runs?limit=3", "/runs?limit=0", "/runs?limit=9999", "/runs/30", "/runs/9999", "/runs/x",
          "/watch", "/accept", "/report?format=json", "/report?format=markdown", "/settings", "/models?provider=claude", "/models?provider=opencode", "/components/nope:x", "/components/brew%3Affmpeg", "/nope"] + [f"/components/{k}" for k in keys]
bad = 0
for route in routes:
    (s1, t1, b1, ms1), (s2, t2, b2, ms2) = ask(rust, route), ask(blood, route)
    try: found = list(differences(json.loads(b1), json.loads(b2)))
    except ValueError: found = [] if b1 == b2 else [f"body {b1[:60]!r} != {b2[:60]!r}"]
    if s1 != s2: found.insert(0, f"status {s1} != {s2}")
    if t1 != t2: found.append(f"content-type {t1} != {t2}")
    same = "identical bytes" if b1 == b2 else "same JSON" if not found else "DIFFERENT"
    bad += bool(found)
    if found or not route.startswith("/components/"):
        print(f"{same:16} {route:28} {len(b1):7} B  rust {ms1:6.1f} ms  blood {ms2:6.1f} ms", *found[:4], sep="\n      " if found else " ")
print(f"{len(routes)} routes, {bad} different")
