# The test runner in Go

Status: draft, three decisions open (below).

`tests/test_runner.sh` (1,184 lines) and `tests/shard_costs.sh` move to Go
under `tests/go`, beside `drift`. The suites, `tests/test_lib.sh` and
`tests/lib/` stay bash: suites source the harness in-process.

## The seam that does not move

The runner and a suite talk through files and four variables, and both stay
as they are, so no suite changes:

- `_HI_COUNTS_FILE`, `_HI_FAILS_FILE`, `_HI_PROGRESS_FILE`, `_HI_REQUIRE_RUN`
  in a suite's environment;
- per suite, in the run directory: `.counts` (`<total> <failed> [skipped]` or
  `SKIP <reason>`), `.fails`, `.fails.flaky`, `.fails.times`, `.progress`,
  `.progress.case`, `.progress.pgid`, and the runner's own `.rc`.

What other tools read off the runner stays byte-identical: `--list` and
`--list-paths` (`coverage_v2.sh`, CI), the summary table, the totals file
(`pages.yml`'s tests badge), the `::error`/`::warning` lines, the step
summary's machine-use table, and the exit status.

## Decisions open

1. **Go becomes a requirement to run any suite.** Today `drift` alone needs
   it, and skips yellow without it. Recommended: `tests/test_runner.sh` stays
   the entry point, builds the runner into `local/bin/` with the `go` on
   `PATH` when the sources are newer than the binary, and refuses naming
   `mise install` when there is none. CI jobs that run suites get
   `actions/setup-go` at `ci.yml`'s pin; the container job (`ci.yml`'s fast
   group in the Alpine image) and WSL get a binary cross-built on the host
   (`GOOS`/`GOARCH`, static), since Go cross-compiles with no toolchain on
   the target.
2. **Windows Git Bash.** A native Windows binary sees Windows PIDs, not
   MSYS ones, so the stall guard cannot `kill -TERM -<pgid>` an MSYS group.
   Recommended: each watched suite starts in a Windows Job Object, and the
   guard ends the job, which ends the whole tree. The other way is handing
   the kill to MSYS's own `kill` by an MSYS PID the suite writes, which keeps
   one code path but leans on MSYS.
3. **The suite table leaves the script.** Go cannot read a bash array, and
   `tests/harness/runner_test.sh` swaps the table by sourcing the runner over
   its own `_HI_TESTS`. Recommended: `tests/suites.tsv`, one row per suite
   (`group`, `name`, `path`) plus one column per cost table (`bashcov`,
   `gitbash`, `e2e`, `backends`), read by the runner, `drift` and CI;
   `runner_test.sh` points `_HI_TESTS_FILE` at a fixture table.

## Steps

**1. The table, and shard costs (no new runtime dependency).** Move
`_HI_TESTS` and the four `_HI_TEST_COSTS_*` strings into `tests/suites.tsv`;
the bash runner reads it with `read`, at bash 3.2 (macOS's). `shard_costs.sh`
becomes `go run ./runner costs`, which rewrites a cost column in place
instead of printing a block to paste, and drops its inline Python.
`runner_test.sh` moves to `_HI_TESTS_FILE`.

**2. The runner.** A `runner` command in `tests/go`, with
`tests/test_runner.sh` building and `exec`ing it. Feature for feature:

- flags and `--help` (`--group`, `--shard`, `--list`, `--list-paths`,
  `--require-run`, `--totals-file`, `--verbose`, `--host-report`), and the
  `_HI_*` levers `--help` lists;
- selection, round-robin shards, and cost-dealt shards in the same order as
  `_hi_deal` (costliest first, onto the cheapest slice, ties by table order);
- three batches: side by side at the CPU count (`_HI_RUNNER_WIDTH`), e2e and
  backends at `_HI_E2E_WIDTH`, bench alone; `--verbose` serial;
- the stall guard (600s side by side, `_HI_SUITE_STALL`) and the run deadline
  (`_HI_RUN_DEADLINE`), each naming the case and listing the suite's
  processes before it ends them (exit 124 and 125);
- a session of its own per watched suite where the run has a terminal
  (`Setsid`, replacing the setsid, perl and python3 ladder), and the
  terminal's modes put back after each suite;
- the progress line, and the CPU and memory sampler (`/proc`, `kern.cp_time`
  on the BSDs, `ps` on macOS) with its report;
- the summary, the failing, flaky and slowest recaps, and the host report,
  which stays bash (`_hi_host_report`) behind a fixed entry script.

Every signal goes through one helper that refuses a target of 1 or less,
signals only a group or process this run started, and has a test feeding it
-1, 0 and 1.

**3. The shellcheck fan-out.** `shellcheck_test.sh`'s `_hi_sc_chunks`
bin-pack becomes a `runner chunks` command, since the lint group already
needs Go.

## Checks

- `runner_test.sh` and `runner_ci_test.sh` pass with no change but the table
  fixture; they drive nested runs and read their stdout.
- Go tests for selection, both shard modes against `_hi_deal`'s output on the
  real table, the `.counts` parser (SKIP, a two-field tally, a read caught
  mid-rewrite), and the signal helper.
- The summary of one `--group fast` run, bash and Go, diffed with the times
  masked.
- Every job that runs suites stays green and under 15 minutes, Go setup
  included: Linux, macOS, Alpine, Git Bash x64 and arm64, WSL, coverage.

## Not in this plan

`tests/lib/`, the suites, `coverage_v2.sh`, `profile.sh`, the trace scripts,
and the `.github/scripts` the shared-file sync owns.
