# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

As of 2026-12-13, branch `dev`.

- v0.8.9 is out (2026-11-29), from a commit CI passed.
- The packages' GPG key is at rest as [RELEASING.md](RELEASING.md) has it,
  from the maintainer's own run on 2026-12-13, which no session can read: a
  restore from the offline copy verified against `packaging/gpg/say-hi.asc`,
  and the everyday keyring lists no secret key.
- 13 is open and nothing blocks it. 1, 2 and 4 to 6 wait on something
  outside this checkout: the shared CI files' batch (1), the 1.0.0 tag (2),
  or an upstream account or review (4 to 6).
- The review of `docs/` of 2026-12-10 (22 docs; `docs/tapes/` and
  `docs/plans/` left out) is closed: every finding is applied, or declined
  under Decisions. The fast, ci, lint and bench groups passed over the first
  twenty-one on 2026-12-13 (16CPU/60GB): 64 suites and 2612 cases, 385 lint
  checks, and the bench group's 10. Over the last twenty-three, which move
  two rows of `scripts/settings`, prettier, markdownlint, typos, mandoc and
  the offline link check passed that day, and no suite has run.
- CI passed on `main` on 2026-12-10, on the merge that brought
  `common/nano.sh`, and on its pull request before it: the container suites on
  the repinned test images, the coverage sweep on the moved actions and
  bashcov 4.0.3, and the two checks that pull request's earlier run of the day
  had failed, the macOS fast suites and a coverage shard.
- The fast, ci, lint and bench groups passed here the same day, before that
  merge (16CPU/60GB): 64 suites and 2612 cases, 385 lint checks, and the bench
  group's 10, the cases for the five dev tools, `common/nano.sh` and zsh's
  login files among them.
- RELEASING.md's two GPG blocks ran here the same day with a probe identity,
  under an everyday agent set to `no-allow-loopback-pinentry`: the restore
  verified against the exported public half, no keyring was left in `/tmp`,
  and `~/.gnupg` held no probe key.
- The e2e group ran here the same day: nine suites of ten passed, the ssh,
  relay, keep and framework sessions among them. `repo` failed in
  `packaging/mkrepo.sh` under a rootless docker: its container's `chown` to
  the caller's ids leaves `repodata/` to a subordinate id there, and gpg
  cannot write the signature beside it.
- Of the backends group, `kube` passed here that day; `podman`, `nerdctl`
  and `nomad` skipped, none of them installed or reachable on this machine.
- Not run: a connect on from a session to a second target; the podman,
  nerdctl and nomad suites over a session's login zsh.
- Not measured on a Mac: that a login zsh there puts Homebrew's nano first,
  and `nano` and `$EDITOR` through `common/nano.sh` in a real session. CI's
  macOS runner did show `/usr/bin/nano` as a link beside `/usr/bin/pico`.
- Open work that is no entry here: the 22 unticked items of
  [the simplify pass](plans/simplify-pass.md), which is paused.
- Open questions: when the 1.0.0 tag is cut, and whether 2 lands before it.

## Order of work

- 13, which nothing blocks.
- 1, once the shared CI files' batch drops `rerun-timeouts.yml`.
- 2, with the 1.0.0 tag.
- 4, 5 and 6 after it, each when its upstream allows.

## Now

### 13. fish's `sudo` wrapper keeps the whole environment (S)

Under `_HI_SUDO_ALIAS=1`, `common/config.fish`'s `sudo` runs a fish function
through `command sudo -E fish -c …`, so the command under it runs as root with
every variable of the session, where bash's and zsh's alias keeps sudo's
reset. A function that wraps `docker` then reaches the daemon `$DOCKER_HOST`
names, a rootless one included, in place of the system's.

- **Do:** pass only the wrapper's two variables
  (`--preserve-env=hi_sudo_fn,function_src` in place of `-E`), once the
  oldest sudo a target may have is checked to take the list form; add a case
  where a function wraps a command and a variable is exported, and the
  command sees the function and not the variable.
- **Ticks when:** the wrapper passes only those two variables and a case
  holds it.

## On hold

### 1. Fewer workflows (S)

`rerun-timeouts.yml` retries hung jobs, where the rule is to fix a slow job in
code. It is a shared CI file, so it is cut in that batch, once the stuck runners
it retries are fixed upstream and the workaround for them is gone. The six
scanners stay as they are: dependency review blocks a new dependency with a high
advisory at the PR, and the image scan, the link check and the tool-versions
report each opened issues that were acted on.

- **Shipped:** its line is out of CONTRIBUTING.md's _What CI runs_, ahead of
  the file.
- **Do:** the batch's sync deletes the workflow. With it goes the exception
  `test_workflow_run_workflows_gate_on_success` makes for it in
  `tests/packaging/packaging_ci_workflows_test.sh`, which that case needs for
  as long as the file is here.
- **Ticks when:** `rerun-timeouts.yml` is gone from this repository.

### 2. The pre-1.0 conversions go at the tag (S)

`scripts/convert_settings.sh` (24 KB, 12 functions) rewrites overlay shapes
nothing after the tag has a contract for.

- **Do:** keep the entry point, which `--install`, `--configure` and
  `--update` call, and drop the pre-1.0 arms and their fixtures, with
  `hi --doctor`'s rows for the same shapes (`_HI_PACKAGES_MIN_PRIORITY`,
  `_HI_OLD_TOGGLES`, the old packages layouts, `_HI_OVERLAY_RENAMES`) and
  their `lib.sh` tables.
- **Ticks when:** the script converts only shapes a 1.x release wrote, and the
  doctor names no older one.

### Release Stages

What the releases after 1.0 wait on, in order. Once its **Ticks when** holds,
an entry leaves as one sentence for the top list of
[CHANGELOG.md](CHANGELOG.md), as the others do. Each is outside this checkout:
an account or an upstream review that lands when it lands.

#### 4. Post 1.0: tldr page (S)

`docs/tldr.md` matches `docs/hi.1` and upstream style.

- **Do:** open the PR against tldr-pages.
- **Ticks when:** merged.

#### 5. Post 1.0: AUR (M)

Registration is closed to new accounts, so `publish-external.yml`'s `aur` job
is written but unexercised.

- **When it reopens:** register, add `AUR_SSH_KEY` as a repository secret, and
  push each package once by hand ([RELEASING.md](RELEASING.md#aur)), then make
  `aur` run from the release itself, with nothing to dispatch.
- **Ticks when:** both packages are live and a release has kept `say-hi`
  current with no human step.

#### 6. Post 1.0: nixpkgs (M)

The flake in this repository is the nix channel until then
([RELEASING.md](RELEASING.md#channels-weighed-and-not-shipped)).

- **Do:** open the package PR against nixpkgs, with a maintainer entry.
- **Ticks when:** merged, and one release's bump has landed through the usual
  update bot or by hand.

## Later

Nothing.

## Decisions

What was weighed and not shipped lives with its subject:
[COMPATIBILITY.md](COMPATIBILITY.md) for targets, OSes and shells, and
[RELEASING.md](RELEASING.md#channels-weighed-and-not-shipped) for channels.
Decided against, with no subject doc of their own:

- **A CI suite for finch.** `setup-backends` does not install finch, so its
  suite would be a row that always reads SKIPPED. Its apt package comes from
  AWS's own repository; the distributions' package named finch is another
  program.
- **A direct link from USAGE.md's `--keep` to its behavior.** The line is
  written from `docs/tapes/usage`, whose row takes one anchor in the tour, a
  click from [INTEGRATIONS.md](INTEGRATIONS.md#terminal-multiplexers); a
  second row form in the docs plugin costs more than that click.
- **The README's requirements cut to a link.** A front page says what hi
  needs; [COMPATIBILITY.md](COMPATIBILITY.md#what-hi-needs) keeps the long
  form.
- **One home for the overlay's lookup order.** Its one copy outside
  [SETTINGS.md](SETTINGS.md#the-overlay) is the 1.x contract's in
  CONTRIBUTING.md, which states what it freezes.
- **The shipped tree under `src/`.** `$_HI_ROOT` is the checkout root,
  `/usr/share/say-hi` and the unpacked payload root at once, which a move would
  end.
- **Splitting a file for its length.** `hi.sh`, `common/core.sh`,
  `common/header.sh`, the workflows, [GLOSSARY.md](GLOSSARY.md) and `hi.1` stay
  whole. A split follows a feature that can be switched off and left out, as
  `common/keep.sh` did.
- **A core-first payload.** Starting the session on a core subset of the tree
  while the rest lands saves one round trip, on a cold ssh connect with no
  command and a small overlay, and nothing for containers or `hi host cmd`. It
  costs a rewrite of the boot probe and bounded waits in the session files.

## Done

Finished entries are the _From the roadmap_ list at the top of
[CHANGELOG.md](CHANGELOG.md).
