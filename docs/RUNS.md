# Run log

Measured runs of CI and of the tools behind it: what was run, on what, and
what it showed.

## Contents

- [mise in place of setup-tools, quick lint](#mise-in-place-of-setup-tools-quick-lint)

## mise in place of setup-tools, quick lint

The `quick lint` job of `ci.yml` installs its seven tools (shellcheck,
actionlint, zizmor, gitleaks, rg, hadolint, freeze) with mise 2026.12.9 from
`.github/mise/quick-lint/`'s `mise.toml` and `mise.lock`, in place of
`.github/actions/setup-tools`, at the same versions. mise's own tarball is
fetched from its GitHub release and sha256-checked; mise and its installs
share one `actions/cache` entry keyed on mise's version and the lock.

**Before**, with setup-tools, read from each run's step times
(`gh run view --json jobs`):

| Run         | Date       | Install step (seconds) | Job (seconds) |
| ----------- | ---------- | ---------------------- | ------------- |
| 50171438674 | 2026-12-17 | 4                      | 36            |
| 50166805641 | 2026-12-17 | 2                      | 23            |
| 50157723136 | 2026-12-17 | 1                      | 23            |
| 49683916368 | 2026-12-16 | 4                      | 31            |

The step times are whole seconds. Run 50171438674, a pull request into
`main`, renders the usage images (7 seconds); the others skip that step.
Whether each install hit the cache was not read from the logs.

**Locally** (`tests/scratch/mise_quick_lint.sh`, mise 2026.12.9, 2026-12-17):
`mise lock --platform linux-x64` took 1.8 seconds, a cold
`mise install --locked` 0.6 seconds and a warm one 0.01 seconds, and each of
the seven tools ran from `mise bin-paths` at its pinned version. Every
checksum in the lock matches `tools.txt`'s but rg's: the lock takes the gnu
asset where `tools.txt` takes the musl one, and the gnu build reports PCRE2
10.45 with JIT. The lock records GitHub attestations as the provenance of
actionlint, hadolint, rg and zizmor, and took the checksums of gitleaks and
shellcheck from mise's `mise-versions` service.

**After**, with mise in CI: not run yet.

**Hosts** harden-runner reports for the mise install: not run yet.
