# Run log

Measured runs of CI and of the tools behind it: what was run, on what, and
what it showed.

## Contents

- [mise in place of tools.txt, quick lint](#mise-in-place-of-toolstxt-quick-lint)

## mise in place of tools.txt, quick lint

A trial ahead of `setup-tools` moving to mise: the `quick lint` job of
`ci.yml` installed its seven tools (shellcheck, actionlint, zizmor, gitleaks,
rg, hadolint, freeze) with mise 2026.12.9 from a `mise.toml` and `mise.lock`
of its own (`.github/mise/quick-lint/`, since deleted), in place of the
`tools.txt` installer, at the same versions. mise's own tarball was fetched
from its GitHub release and sha256-checked; mise and its installs shared one
`actions/cache` entry keyed on mise's version and the lock. `setup-tools`
now installs this way for every job.

**Before**, with the `tools.txt` installer, read from each run's step times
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

**Locally** (`mise_quick_lint.sh`, since deleted; mise 2026.12.9, 2026-12-17):
`mise lock --platform linux-x64` took 1.8 seconds, a cold
`mise install --locked` 0.6 seconds and a warm one 0.01 seconds, and each of
the seven tools ran from `mise bin-paths` at its pinned version. Every
checksum in the lock matches `tools.txt`'s but rg's: the lock takes the gnu
asset where `tools.txt` takes the musl one, and the gnu build reports PCRE2
10.45 with JIT. The lock records GitHub attestations as the provenance of
actionlint, hadolint, rg and zizmor, and took the checksums of gitleaks and
shellcheck from mise's `mise-versions` service.

**After**, with mise in CI, read the same way:

| Run         | Date       | Cache | Restore (seconds) | Install step (seconds) | Save (seconds) | Job (seconds) |
| ----------- | ---------- | ----- | ----------------- | ---------------------- | -------------- | ------------- |
| 50201923818 | 2026-12-18 | cold  | 0                 | 3                      | 3              | 38            |
| 50204387423 | 2026-12-18 | warm  | 1                 | 0                      | 1              | 31            |

Both runs are pull requests into `main`, so they render the usage images (10
and 8 seconds), as run 50171438674 above did. A cold cache downloads mise and
all seven tools in the install step and saves them at the job's end; a warm
one restores them and the install step finds every tool in place.

**Hosts**: harden-runner, at `egress-policy: block`, blocked nothing in either
run (no annotation on the job), so the mise install reached only the job's
allowed endpoints, which are unchanged. Which of them it called is on
the run's StepSecurity insights page, not in the job's annotations.
