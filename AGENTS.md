This is a Blood package (`package.blood` + `.blood` files).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` and `blood test` after edits (both auto-sync disk).
The version of Blood is written only in `workspace.blood` and `package.lock`. `.github/workflows/upgrade.yml` opens a pull request when there's a new one, and merges it if nothing else changes and the tests pass.
