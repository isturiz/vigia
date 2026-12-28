# vigia

[![CI](https://github.com/isturiz/vigia/actions/workflows/ci.yml/badge.svg)](https://github.com/isturiz/vigia/actions/workflows/ci.yml)

Tells you what on your Mac needs attention, and why: a local security analyzer for the
software you have installed and how it is configured.

It takes stock of what is there (Homebrew, npm, pnpm, Bun, uv, pipx, Cargo, the apps in
`/Applications` and anything you add by hand), looks it up in vulnerability databases, and
asks an AI agent what a scanner cannot answer:

- Does this CVE apply to the version and build you have?
- Is the upgrade a security fix, or does it have known regressions?
- What about the apps and tools no scanner covers?
- Which telemetry, install-script or auto-update settings are worth changing?

![The overview, with made-up data](docs/overview.png)

A *vigia* is a warning on a nautical chart about a hazard that was reported and never
confirmed. In Spanish it is also a lookout.

> [!WARNING]
> vigia is written in [Blood](https://github.com/anomalyco/blood), which is pre-alpha, and so
> are the SQLite engine and the TLS it uses. Nobody has audited either. Try it, but do not
> let it be the only thing you trust.

## Install

You need macOS 15 or later on Apple Silicon, the Xcode Command Line Tools and
[Blood](https://blood-lang.org). There are no binaries to download: it is built on your Mac.

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"

git clone https://github.com/isturiz/vigia.git && cd vigia
scripts/install.sh            # ~/.local/bin/vigia
scripts/install-desktop.sh    # ~/Applications/vigia.app

vigia doctor                  # what it found: AI providers, package managers, service
vigia service install         # answers in the background, with launchd
vigia settings use claude     # or anthropic, or opencode: who analyzes, if you want it
vigia run                     # the first run
```

`workspace.blood` pins the version of Blood, which offers to download it if you have another.

To try it without installing anything, `scripts/try.sh` opens the window on a service of its
own, in `~/.vigia-try`, with the AI and the schedule off. Fixes do change your Mac.

To remove it, run `vigia service uninstall` and delete `~/.local/bin/vigia`,
`~/Applications/vigia.app`, `~/.local/state/vigia`, `~/.config/vigia` and
`~/Library/Application Support/vigia`.

## Using it

```sh
vigia status                      # what needs attention
vigia show brew:ffmpeg            # everything known about one component
vigia fix builtin:gh-telemetry    # shows the command, asks, applies it, checks again
vigia accept add brew:ffmpeg verdict --reason "only local media"
vigia watch add neovim --regex 'NVIM v(\S+)' -- nvim --version
vigia brief brew:ffmpeg | pbcopy  # the same as text, to ask any AI chat about it
vigia settings                    # provider, model, language, what is automatic
vigia --help                      # the rest
```

`vigia desktop` opens the app, in English or Spanish. ⌘/ lists its shortcuts.

vigia never upgrades anything: it gives you the command, for whatever installed the
component.

## What it does by itself

Nothing, until you turn it on. The background service answers the command line and the app,
and the app has a page, *Settings → Automatic*, with everything vigia can do without being
asked, whether it is on, and when it does it next:

![The Automatic page, with made-up data](docs/automatic.png)

| Once a day | Setting | What it uses |
|---|---|---|
| Look for vulnerabilities | `schedule.vulnerabilities` | The package managers, Homebrew and OSV.dev |
| Check settings | `schedule.checks` | Nothing but your Mac |
| Analyze with AI | `schedule.analysis` | Your AI provider. It looks for vulnerabilities first |

```sh
vigia settings                                # what is on
vigia settings set schedule.vulnerabilities true
vigia settings set schedule.time 08:00        # 09:30 by default
```

What you turn on waits for its hour: it never starts at once. If the Mac was asleep, it
starts when it wakes. vigia never hooks into your shell, upgrades anything or changes a
setting by itself.

## How a run works

1. **Inventory.** Read-only commands of each package manager, and the `Info.plist` of apps.
   Catalogs are not refreshed: there is no `brew update`.
2. **Scan.** `brew vulns` for formulae, and [OSV.dev](https://osv.dev) for npm, PyPI and
   crates.io.
3. **Plan.** What is new, changed or was last looked at long ago, most urgent first, up to 12
   components per run.
4. **Analyze.** One agent per component. It can search the web and read pages, and nothing
   else: no shell, no files, no MCP servers. Its answer has to match a schema, and a verdict
   that asks you to act needs sources.
5. **Check.** Settings are read on your Mac, by vigia. The agent proposes what to look at and
   never sees the values.

When something fails, the run says what it was, to what it happened and what to do, with the
error as it came underneath. If it would happen to every component (no network, no session or
key, no plan or credit left), the run confirms it with a second one, stops asking and leaves
the rest for the next run. What a source cannot say this time stays as it was the last time.

A fix proposed by the agent can only give a known package manager setting its safe value, or
flip a switch that sends less of you away or keeps something up to date. It cannot touch
registries, certificates, proxies, credentials, git, macOS's own settings or variables such
as `PATH`. That is checked when the analysis arrives and again before it runs, and nothing
runs until you ask.

The agent reads pages anyone can write, so vigia treats what it answers as hostile, and says
which texts, commands and links are the AI's. [docs/threat-model.md](docs/threat-model.md)
has what somebody could try, what stops it and what does not. To report a hole, see
[SECURITY.md](SECURITY.md).

## AI providers

vigia does not choose one for you. Until you do, a run takes stock, scans and checks your
settings, and leaves out the analysis.

| Provider | What it uses | What it needs |
|---|---|---|
| `claude` | Your [Claude Code](https://code.claude.com) plan | `claude`, signed in |
| `anthropic` | Anthropic's API, paid per token | `vigia api-key set`; the key stays in the keychain |
| `opencode` | Any account [OpenCode](https://opencode.ai) 2 has | `opencode auth login` |

```sh
vigia models opencode
vigia settings use claude opus --effort high
vigia settings set agent.max_per_run 5
```

Verdicts expire: `watch` and `hold` in 2 days, `upgrade_now`, `upgrade_ok` and `unknown`
in 7, `clean` in 30. If nothing else changed by then, vigia first asks whether there is
news since the analysis, with a few searches and the lowest effort of the model, and only
repeats it whole if there may be. This quick recheck never changes a verdict. After three
in a row, or 30 days, the analysis is whole again, so `clean` never gets one; `vigia run
--force` does not use it either. Turn it off with `vigia settings set agent.quick_recheck
false`, or give it a model of its own, from `vigia models`, with `agent.quick_model`.

Every analysis uses your plan or your money. `vigia runs` shows the tokens of each run,
and the cost when the provider reports it. `vigia settings set agent.enabled false` turns the
analysis off and keeps your choice.

With `claude`, vigia runs the Claude Code you installed, as it is, signed in by you: it never
sees your credentials. [Anthropic's terms](https://code.claude.com/docs/en/legal-and-compliance)
say what your plan may be used for.

## What leaves your Mac

- **To OSV.dev:** names, ecosystems and versions of packages.
- **To the AI provider:** public facts about a component, such as its name, version, homepage
  and known vulnerabilities, and what the agent searches for. Never where it is installed, the
  values of your settings or the contents of a file. Claude Code tells the model the email of
  your account by itself: vigia looks at each page and search it asks for, and refuses the ones
  that carry it.
- **To GitHub and the registries:** what `brew vulns`, `npm outdated`, `pnpm outdated` and
  `uv tool list --outdated` send by themselves.

There is no telemetry. The service listens on a Unix socket only you can open.

## Files

| What | Where |
|---|---|
| Settings | `~/.config/vigia/config.toml` |
| Database, socket and logs | `~/.local/state/vigia` |
| Preferences of the app | `~/Library/Application Support/vigia` |

`VIGIA_CONFIG`, `VIGIA_STATE_DIR` and `VIGIA_SOCKET` change the first two. The state folder
must be private to you (`chmod 700`), or the service refuses to start.

macOS keeps background programs out of other apps' data. The checks that need it say so; give
Full Disk Access to `~/.local/bin/vigia` if you want them evaluated.

## Development

| Package | What it has | Depends on |
|---|---|---|
| `schema` | Components, findings, checks, runs, settings and the messages of the API | |
| `client` | The API over the socket, following events, and findings as text for an AI chat | `schema` |
| `core` | Inventory, vulnerability scans, checks and fixes, AI providers, runs, schedule, store and server | `schema` |
| `cli` | `vigia` | all of them but `desktop` |
| `desktop` | The window. `state/` decides, `views/` draws, `worker.blood` talks to the service and `loop.blood` runs the real window | `schema`, `client` |

```sh
blood pkg fetch    # the first time, and when package.lock changes
blood check
blood test
blood build vigia.cli.main -o build/vigia
blood build vigia.desktop.main -o build/vigia-desktop

build/vigia-desktop --scenes                              # the names of the scenes
build/vigia-desktop --scene overview --out overview.png   # draws one, with made-up data
```

The state of the window is plain data. What has to happen outside it (asking the service,
copying, opening a page) is left as a list of deeds for the loop, so scenes and tests need
neither a service nor a screen. Headless tests do not see AppKit: `tools/drive-window.sh`
opens the real window and drives it, against a test service.

The key of a message is its text in English, and `desktop/i18n/es.blood` has the Spanish. A
test looks for the ones that miss a translation. `scripts/make-icon.py` draws the icon (it
needs [uv](https://docs.astral.sh/uv/)).

A trap (an index out of range, an overflow) ends the process it happens in. So each run is
another process of the same program, and each analysis one more (`core/engine/apart.blood`):
what traps is lost and nothing else.

vigia was first written in Rust. [docs/rust-port.md](docs/rust-port.md) says how the two were
compared and where they differ.

## Not verified yet

- **Notifications** were followed up to what macOS is given; none was seen on a screen.
- **Blood's TLS** carries the key of Anthropic's API, if you use that provider. It works, and
  nobody has audited it.

## License

[MIT](LICENSE)
