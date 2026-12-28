"""Let the Rust and the Blood servers take stock of made-up machines and compare the results.

    python3 tools/made-up-machine.py RUST_BINARY BLOOD_BINARY FIXTURES

FIXTURES is `crates/vigia-core/tests/fixtures` of the Rust version. Every machine is a
home directory with stand-ins for the package managers: what they print is what the real
ones printed once, or what they print when something is wrong. No AI is used. Public
package names of the fixtures are looked up in OSV.
"""
import http.client, json, os, plistlib, re, shutil, socket, stat, subprocess, sys, tempfile, time

RUST, BLOOD, FIXTURES = (os.path.abspath(p) for p in sys.argv[1:4])
fixture = lambda name: open(f"{FIXTURES}/{name}").read()

class Unix(http.client.HTTPConnection):
    def __init__(self, path): super().__init__("v"); self.path = path
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.settimeout(120); self.sock.connect(self.path)

def ask(path, route, method="GET", body=None):
    c = Unix(path); c.request(method, route, body, {"content-type": "application/json"} if body else {}); r = c.getresponse()
    return r.status, r.read().decode()

def script(path, body):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write(f"#!/bin/sh\n{body}\n"); os.chmod(path, 0o755)

def tool(home, name, answers, otherwise="exit 1"):
    """A stand-in: `answers` maps its arguments to (what it prints, errors, exit code)."""
    cases = ""
    for i, (args, (out, err, code)) in enumerate(answers.items()):
        for kind, text in (("out", out), ("err", err)): open(f"{home}/said/{name}-{i}.{kind}", "w").write(text)
        cases += f"'{args}') cat '{home}/said/{name}-{i}.out'; cat '{home}/said/{name}-{i}.err' >&2; exit {code} ;;\n"
    script(f"{home}/bin/{name}", f'case "$*" in\n{cases}*) {otherwise} ;;\nesac')

def ok(text): return (text, "", 0)

def app(home, name, id, version, electron=None, binary=True, dir="Applications", **more):
    contents = f"{home}/{dir}/{name}.app/Contents"; os.makedirs(contents, exist_ok=True)
    info = {k: v for k, v in {"CFBundleIdentifier": id, "CFBundleShortVersionString": version, **more}.items() if v is not None}
    plistlib.dump(info, open(f"{contents}/Info.plist", "wb"), fmt=plistlib.FMT_BINARY if binary else plistlib.FMT_XML)
    if electron:
        inner = f"{contents}/Frameworks/Electron Framework.framework/Resources"; os.makedirs(inner)
        plistlib.dump({"CFBundleVersion": electron}, open(f"{inner}/Info.plist", "wb"))
    return f"{home}/{dir}/{name}.app"

MANAGERS = {
    "brew": {"info --json=v2 --installed": "brew-info.json", "outdated --json=v2 --greedy": "brew-outdated.json", "vulns --json --max-summary 0": "brew-vulns.json"},
    "npm": {"ls --global --json --depth=0": "npm-ls.json"}, "pnpm": {"ls --global --json --depth=0": "pnpm-ls.json"},
    "bun": {"pm ls --global": "bun-pm-ls.txt"}, "uv": {"tool list": "uv-tool-list.txt"}, "pipx": {"list --json": "pipx-list.json"},
    "cargo": {"install --list": "cargo-install-list.txt"},
}

def captured(home):
    """What the real tools printed once."""
    said = {name: {args: ok(fixture(file)) for args, file in answers.items()} for name, answers in MANAGERS.items()}
    # `brew outdated` and `npm outdated` say so with their exit code.
    said["brew"]["outdated --json=v2 --greedy"] = (fixture("brew-outdated.json"), "", 1)
    said["npm"]["outdated --global --json"] = ('{"npm": {"current": "11.13.0", "wanted": "12.2.3", "latest": "12.2.3"}, "corepack": {"latest": "0.35.0"}}', "", 1)
    said["pnpm"]["outdated --global --format json"] = ('{"@elevenlabs/cli": {"current": "1.7.1", "latest": "1.17.0"}}', "", 1)
    said["uv"]["tool list --outdated"] = ok("mlx-audio v0.6.7 [latest: 0.6.10]\n- mlx_audio.convert\n")
    for name, answers in said.items(): tool(home, name, answers)
    # What cargo has on record is here, except for ripgrep's binary.
    os.makedirs(f"{home}/.cargo/bin")
    open(f"{home}/.cargo/.crates.toml", "w").write('[v1]\n"cargo-edit 0.13.7 (registry+https://github.com/rust-lang/crates.io-index)" = ["cargo-add"]\n"ripgrep 14.1.1 (registry+https://github.com/rust-lang/crates.io-index)" = ["rg"]\n')
    open(f"{home}/.cargo/bin/cargo-add", "w").close()
    return ""

def broken(home):
    """Every tool fails its own way."""
    tool(home, "brew", {"info --json=v2 --installed": ("", "Error: one\nError: two\nError: three\nError: four\n", 1), "outdated --json=v2 --greedy": ok("{}")})
    tool(home, "npm", {"ls --global --json --depth=0": ok("not json")})
    tool(home, "pnpm", {"ls --global --json --depth=0": ("", "ERR_PNPM_NO_GLOBAL_BIN_DIR  Unable to find the global bin directory\n", 1)})
    tool(home, "bun", {"pm ls --global": ("", "error: No package.json was found for directory\n", 1)})
    tool(home, "uv", {"tool list": ("half v1.0\n", "warning: broken\n", 2), "tool list --outdated": ("", "no", 2)})
    tool(home, "pipx", {"list --json": ("", "", 0)})
    script(f"{home}/bin/cargo", "kill -9 $$")
    script(f"{home}/bin/silent", "exit 0"); script(f"{home}/bin/loud", "echo version 3.2.1; exit 4")
    return "".join(f'[[watch]]\nname = "{n}"\ncommand = {json.dumps(c)}\n{more}\n' for n, c, more in [
        ("silent", ["silent"], ""), ("loud", ["loud"], ""), ("absent", ["no-such-program", "--version"], ""),
        ("unmatched", ["/bin/echo", "3.2.1"], "regex = 'version (\\d+)'"), ("blank", ["/bin/echo", "x"], "regex = 'x( *)'")])

def empty(home):
    """Everything is installed and has nothing."""
    tool(home, "brew", {"info --json=v2 --installed": ok('{"formulae": [], "casks": []}'), "outdated --json=v2 --greedy": ok(""), "vulns --json --max-summary 0": ok('{"findings": []}')})
    tool(home, "npm", {"ls --global --json --depth=0": ok('{"name": "lib"}'), "outdated --global --json": ok("{}")})
    tool(home, "pnpm", {"ls --global --json --depth=0": ok("[]")}); tool(home, "bun", {"pm ls --global": ok("\n")})
    tool(home, "uv", {"tool list": ok("No tools installed\n")}); tool(home, "pipx", {"list --json": ok('{"venvs": {}}')}); tool(home, "cargo", {"install --list": ok("")})
    return ""

def apps(home):
    """Apps that update themselves, that casks installed, that are gone and that cannot be read."""
    for name in ("npm", "pnpm", "bun", "uv", "pipx", "cargo"): tool(home, name, {})
    A = f"{home}/Applications"
    app(home, "Notes", "md.obsidian", "1.12.7", electron="39.8.3", CFBundleVersion="0.1", CFBundleName="Notes")
    data = f"{home}/Library/Application Support/obsidian"; os.makedirs(f"{data}/obsidian-8.0.0.asar")
    for n in ("1.9.14.asar", "1.15.1.asar", "1.15.asar", "next.asar", "9.9.9.asar.part"): open(f"{data}/obsidian-{n}", "w").close()
    app(home, "Text", "com.example.text", None, binary=False, CFBundleVersion="77", CFBundleDisplayName="Tëxt & Co <2>")
    app(home, "Spark", "com.example.spark", "2.1", SUFeedURL="https://example.com/a.xml", CFBundleVersion="2.1")
    os.makedirs(f"{app(home, 'Store', 'com.example.store', '5.0')}/Contents/_MASReceipt")
    os.makedirs(f"{app(home, 'Framework', 'com.example.framework', '5.0.0-beta')}/Contents/Frameworks/Sparkle.framework")
    app(home, "Apple", "com.apple.thing", "1.0"); os.makedirs(f"{A}/Empty.app/Contents"); app(home, "Nameless", None, "1.0"); app(home, "Folder", "com.example.inner", "1", dir="Applications/Suite")
    os.makedirs(f"{A}/Garbage.app/Contents"); open(f"{A}/Garbage.app/Contents/Info.plist", "wb").write(b"bplist00garbage")
    casks, listed = [], []
    def cask(token, installed, version, artifacts, bundle=None, **more):
        if bundle: app(home, token, f"com.example.{token}", bundle)
        casks.append({"token": token, "full_token": token, "version": version, "installed": installed, "artifacts": artifacts, **more}); listed.append(token)
    at = lambda token: [{"app": [f"{token}.app"], "target": f"{A}/{token}.app"}]
    cask("major", "16.0.0", "17.0.0", at("major"), "16.2.0"); cask("build", "2.2.3,20963", "2.2.5,21124", at("build"), "2.2.5")
    cask("ahead", "3.7.0", "3.7.0", at("ahead"), "3.8.0"); cask("odd", "1.100.62.0", "1.101.5.0", at("odd"), "158.1.100.62")
    cask("same", "4.4.0", "4.5.0", at("same"), "4.4.0", auto_updates=False, desc="Same", homepage="https://github.com/a/same.git"); cask("words", "2026-12", "latest", at("words"), "nightly")
    cask("gone", "1.0", "2.0", at("gone"), disabled=True); cask("half", "1.0", "1.0", [*at("half"), {"binary": ["x"], "target": f"{home}/bin/npm"}], deprecated=True)
    app(home, "Outer", "com.example.outer", "1.0"); app(home, "Inner", "com.example.inner2", "9.0", dir="Applications/Outer.app/Contents/Helpers")
    cask("nested", "1.0", "1.0", [{"pkg": ["x.pkg"]}, {"binary": [f"{A}/Outer.app/Contents/Helpers/Inner.app/Contents/MacOS/in"], "target": f"{home}/bin/npm"}])
    cask("extras", "1.0", "1.0", [{"zsh_completion": ["_x"], "target": f"{home}/nowhere/_x"}, {"manpage": ["x.1"], "target": f"{home}/nowhere/x.1"}])
    formulae = [
        {"name": "kept", "full_name": "kept", "installed": [{"version": "1.0"}, {"version": "1.1_2", "installed_on_request": True}], "linked_keg": None, "pinned": True, "urls": {"stable": {"url": "https://www.github.com/o/kept/archive/x.tgz"}}},
        {"name": "short", "full_name": "me/tap/short", "tap": "me/tap", "installed": [{"version": "0.1"}], "linked_keg": "0.1", "homepage": "https://codeberg.org/me/short", "deprecated": True, "disabled": True, "urls": None}, {"name": "none", "full_name": "none", "installed": [], "linked_keg": None}]
    vulns = {"findings": [
        {"formula": "short", "repo_url": "https://example.com/r", "vulnerabilities": [{"id": "CVE-1", "severity": "MODERATE", "aliases": ["GHSA-1"], "fixed_versions": ["0.2"]}, {"id": "CVE-2", "severity": None, "summary": "áé"}]},
        {"formula": "unknown", "vulnerabilities": [{"id": "CVE-3"}]}], "skipped_formulae": ["kept"], "unscanned_formulae": {"other": "why"}}
    body = {"info --json=v2 --installed": ok(json.dumps({"formulae": formulae, "casks": casks})), "vulns --json --max-summary 0": (json.dumps(vulns), "", 1),
            "outdated --json=v2 --greedy": ok(json.dumps({"formulae": [{"name": "short", "current_version": "0.2"}], "casks": []}))}
    body |= {f"list --cask --versions {t}": ok(f"{t} 1.0\n") for t in listed}
    tool(home, "brew", body)
    return ""

def watched(home):
    """The same program, wherever each installer puts it."""
    empty(home); entries = []
    def put(name, real, link=None):
        script(f"{home}/{real}", f"echo {name} v24.1.{len(entries)}")
        if link: os.makedirs(os.path.dirname(f"{home}/{link}"), exist_ok=True); os.symlink(f"{home}/{real}", f"{home}/{link}")
        entries.append((f"w{len(entries)}", [f"{home}/{link or real}", "--version"]))
    put("node", ".local/share/fnm/node-versions/v24.1.0/installation/bin/node", "links/a/node"); put("node", ".nvm/versions/node/v24.1.0/bin/node")
    put("node", ".volta/bin/volta-shim", ".volta/bin/node"); put("node", ".volta/tools/image/node/24/bin/node"); put("node", ".local/share/mise/installs/node/24/bin/node")
    put("mise", ".local/bin/mise", ".local/share/mise/shims/python3"); put("mise", ".local/bin/mise2", ".local/share/mise/shims/unusual"); put("node", ".asdf/installs/nodejs/24/bin/node")
    put("asdf", ".asdf/shims/node"); put("asdf", ".asdf/shims/go"); put("nvim", ".local/share/bob/nvim-bin/nvim"); put("rustc", ".rustup/toolchains/1.90.0-aarch64-apple-darwin/bin/rustc")
    put("rustup", ".cargo/bin/rustup"); os.symlink(f"{home}/.cargo/bin/rustup", f"{home}/.cargo/bin/rustc"); entries.append(("w-rustc", [f"{home}/.cargo/bin/rustc"]))
    open(f"{home}/.rustup/settings.toml", "w").write('version = "12"\ndefault_toolchain = "stable-aarch64-apple-darwin"\n')
    put("claude", ".local/share/claude/versions/2.1.0", ".local/bin/claude"); put("opencode", ".opencode/bin/opencode"); put("bun", ".bun/bin/bun"); put("deno", ".deno/bin/deno"); put("uv", ".local/bin/uv")
    os.makedirs(f"{home}/.config/uv"); open(f"{home}/.config/uv/uv-receipt.json", "w").write("{}")
    put("tsc", "opt/lib/node_modules/typescript/bin/tsc", "links/b/tsc"); put("x", "opt/lib/node_modules/@scope/x/bin/x", "links/c/x"); put("y", "opt/Cellar/yarn/1/libexec/lib/node_modules/yarn/bin/yarn", "links/d/yarn")
    put("npm", "opt/Cellar/node@24/24/lib/node_modules/npm/bin/npm", "links/e/npm"); put("z", ".bun/install/global/node_modules/@s/z/bin/z", "links/f/z"); put("ruff", ".local/share/uv/tools/ruff/bin/ruff"); put("black", ".local/pipx/venvs/black/bin/black")
    put("jq", "opt/Cellar/jq/1.8/bin/jq", "links/g/jq"); put("code", "opt/Caskroom/code/1/code", "links/h/code"); put("own", "src/own")
    entries += [("git", ["git", "--version"]), ("dev", ["/bin/echo", "NVIM v0.12.0-dev-1234+gabc", "Build 1.2.3"])]
    return "".join(f'[[watch]]\nname = "{n}"\ncommand = {json.dumps(c)}\n' for n, c in entries) + 'regex = \'NVIM v(\\S+)\'\necosystem = "NPM"\nrepository = "https://github.com/neovim/neovim"\nhomepage = "https://neovim.io"\n'

TIME = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z")
def plain(text): return TIME.sub("<time>", text)

def serve(which, home, config):
    state = f"{home}/{which}"; os.makedirs(state, 0o700)
    open(f"{state}/config.toml", "w").write(f'[agent]\nenabled = false\n[schedule]\nenabled = false\n[sources]\napp_dirs = ["~/Applications", "~/Nowhere"]\n[checks]\nshell = "/bin/sh"\n{config}')
    env = {"HOME": home, "PATH": f"{home}/bin:/usr/bin:/bin", "SHELL": "/bin/sh", "TMPDIR": state, "LANG": "en_US.UTF-8",
           "VIGIA_STATE_DIR": state, "VIGIA_CONFIG": f"{state}/config.toml", "VIGIA_SOCKET": f"{state}/s"}
    server = subprocess.Popen([RUST if which == "r" else BLOOD, "serve", "--no-scheduler"], env=env, stdout=open(f"{state}/log", "w"), stderr=subprocess.STDOUT)
    try:
        for _ in range(200):
            if os.path.exists(f"{state}/s"): break
            time.sleep(0.05)
        status, body = ask(f"{state}/s", "/runs", "POST", "{}")
        if status != 200: return {"run": body}
        run = json.loads(body)["run_id"]
        while json.loads(ask(f"{state}/s", f"/runs/{run}")[1])["status"] == "running": time.sleep(0.1)
        out = {route: plain(ask(f"{state}/s", route)[1]) for route in (f"/runs/{run}", "/inventory", "/findings", "/report?format=markdown", "/watch")}
        # Each server says where its own files are.
        return {route: text.replace(state, "<state>") for route, text in out.items()}
    finally:
        server.terminate(); server.wait(20)

def lines(text):
    """One line per thing, so a difference names it."""
    try: data = json.loads(text)
    except ValueError: return text.splitlines()
    out = []
    for key, value in (data.items() if isinstance(data, dict) else []):
        out += [f"{key}: {json.dumps(v, ensure_ascii=False, sort_keys=True)}" for v in value] if isinstance(value, list) else [f"{key}: {json.dumps(value, ensure_ascii=False, sort_keys=True)}"]
    return out

bad = 0
for machine in (captured, broken, empty, apps, watched):
    home = os.path.realpath(tempfile.mkdtemp(prefix="v")); os.makedirs(f"{home}/said")
    try:
        config = machine(home)
        rust, blood = serve("r", home, config), serve("b", home, config)
        print(f"{machine.__name__}: {len(json.loads(rust['/inventory'])['items'])} components, {len(json.loads(rust['/findings'])['checks'])} checks, errors {json.loads(next(v for k, v in rust.items() if k.startswith('/runs/')))['errors']}")
        for route in rust:
            a, b = rust[route], blood.get(route, "")
            print("  identical bytes " if a == b else "  DIFFERENT       ", route); bad += a != b
            if a != b:
                x, y = lines(a), lines(b)
                for line in [l for l in x if l not in y][:6]: print("     rust ", line[:600])
                for line in [l for l in y if l not in x][:6]: print("     blood", line[:600])
    finally: shutil.rmtree(home, ignore_errors=True)
print("nothing differs" if not bad else f"{bad} answers differ")
sys.exit(bool(bad))
