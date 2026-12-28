# From Rust to Blood

vigia was first written in Rust, in a repository that is not public. This one speaks the same
HTTP API over the same Unix socket and uses the same database and `config.toml`, so either
client worked with either server. That made the Rust version the reference to compare with.

The comparison was done with Blood 0.0.19. After moving to 0.0.25, the output of 12 commands
on a copy of a real database was compared again with the 0.0.19 build, and it was the same.

## What is different

- Costs keep the digits in the database. The Rust server changes the last one of some,
  because `serde_json` reads floats approximately without `float_roundtrip`.
- A run id that is not a number, or a route that does not exist, answers with another error.
- `vigia --help-all` shows `agent-schema`, which is for the service itself.
- Each run and each analysis is another process, because there is no way back from a trap. The
  Rust version contains a crash inside a run without that. What the service does by itself,
  which is answering requests and looking at the schedule, still ends it, and launchd starts it
  again after 30 seconds.

## How far it was checked

Each version on its own copy of one real database: the 24 routes, the 36 commands with their
options, 517 command outputs and a whole run without AI. What differs is above, plus the
wording of a few usage errors and of what is said about JSON that cannot be read.

Every test of the Rust version was matched with one here, and written where it was missing.
Two have no equivalent: what goes to an AI chat is covered by comparing it for every
component, and the window that follows the service down and back up was driven by hand.

A program broken on purpose showed what a trap costs: one in an analysis fails that
component, one in a run fails that run, and the service goes on. Killing the service leaves
nothing working behind it.

On five invented machines both servers agreed byte for byte, but for that wording. The
database was the same file for both: each one opened what the other left, and brought an older
one up to date.

That was before the daily run became three tasks, all of them off until they are turned on.
Since then this version keeps one more table and other keys under `[schedule]`, and the Rust
one does not open its database.

Real analyses were done with Claude Code, Anthropic's API and OpenCode, and one with OpenCode was
canceled as its process started: it left nothing running.

## The tools

They need a build of the Rust version, so they are here as a record of how it was done.

- `tools/compare.py` asks both servers the same and prints what differs. Each needs its own
  copy of the same database.
- `tools/made-up-machine.py` lets both servers take stock of invented machines, whose package
  managers answer what the real ones did once or fail in every way, and compares the results.
