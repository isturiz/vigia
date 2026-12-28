# Security

## Supported versions

Only the latest commit of `main`. There are no releases yet: vigia is built on your Mac, and
getting a fix is updating the repository and installing it again.

```sh
git pull --ff-only
scripts/install.sh && scripts/install-desktop.sh && vigia service install
```

## Reporting a vulnerability

Please do not open an issue. Use
[a private report](https://github.com/isturiz/vigia/security/advisories/new), which only the
maintainer sees.

It helps to know what somebody gets and from where (a page the AI reads, another user of the
Mac, a package), the steps, and your versions: `vigia --version`, `sw_vers` and the AI
provider's program. Leave out your own findings and settings, which say what you have
installed.

This is one person's project, so there is no promised time and no bounty. You will get an
answer, and credit in the advisory if you want it. The fix goes out before the description.

## What counts

[docs/threat-model.md](docs/threat-model.md) says what vigia defends from and what it does not
cover. Getting past one of those defenses is a vulnerability, and so is something that should
be there and is not. That the AI can be wrong is known, and an ordinary issue.

A vulnerability in something vigia found on your Mac is for whoever makes it.
