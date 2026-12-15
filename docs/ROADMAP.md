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
- 13 (fish's `sudo` keeps sudo's reset environment) and 15 (the
  harden-runner test's `dns-experiment` pass) are done and in
  [CHANGELOG.md](CHANGELOG.md); 14 is written, uncommitted, and waits on a
  real login. 2 and 4 to 6 wait on something outside this checkout: the
  1.0.0 tag (2), or an upstream account or review (4 to 6).
- Over all three, here on 2026-12-13 (16CPU/60GB), `tests/check.sh --fast`,
  the fast and ci groups (64 suites, 2605 cases), the lint group (383 checks)
  and the bench group's 10 passed, none skipped.
- CI passed on `main` on 2026-12-13 at `bf0bc30`, which holds the closed
  review of `docs/`, the deleted `rerun-timeouts.yml`, the shared CI files'
  sync, the finished simplify pass and the `packaging/mkrepo.sh` fix: CI,
  CodeQL, coverage, the image scan, the link check and tool versions.
- The sync took the `dns-experiment` step out of `codeql.yml` and
  `tool-versions.yml` and the `audit` out of `release-note.yml`; the test's
  pass for that step is 15.
- Here on 2026-12-13 (16CPU/60GB), before that merge: the fast group (58
  suites, 2407 cases) and the lint group (385 checks) passed after the
  simplify pass; the e2e group's `repo` passed all eight cases under a
  rootless docker over the `mkrepo.sh` fix, and its other nine suites passed
  before it. Of the backends group, `kube` passed; `podman`, `nerdctl` and
  `nomad` skipped, none installed or reachable on this machine.
- RELEASING.md's two GPG blocks ran here on 2026-12-10 with a probe identity:
  the restore verified against the exported public half, and no keyring or
  probe key was left behind.
- Not run: a connect on from a session to a second target; the podman,
  nerdctl and nomad suites over a session's login zsh.
- Not measured on a Mac: that a login zsh there puts Homebrew's nano first,
  and `nano` and `$EDITOR` through `common/nano.sh` in a real session. CI's
  macOS runner did show `/usr/bin/nano` as a link beside `/usr/bin/pico`.
- Open questions: when the 1.0.0 tag is cut, and whether 2 lands before it.

## Order of work

- 16, before the shared CI files' sync that brings shellcheck 0.12.0 is
  marked ready.
- 14, once a real login shows it.
- 2, with the 1.0.0 tag.
- 4, 5 and 6 after it, each when its upstream allows.

## Now

### 14. The header's container count wakes a socket-activated daemon (S)

With `containers` in `_HI_HEADER_ORDER`, `common/header.sh`'s probe runs
`<cli> container ls -q` at every shell's start. Where the daemon starts on its
socket's first connection (systemd's `docker.socket`, a rootless daemon behind
a relay socket, podman's socket), that probe is the connection: the daemon
runs from the first terminal of a login, with no container to count. Seen on
2026-12-13 with a rootless docker, started in the second a login's first
terminal opened.

- **Done, unticked:** each container lane first resolves its CLI's unix
  socket (docker's `DOCKER_HOST` or `/var/run/docker.sock`, podman's
  `CONTAINER_HOST`, nerdctl's `CONTAINERD_ADDRESS` or containerd's default)
  and asks `systemctl list-sockets`, in the user's scope for a path under
  `$XDG_RUNTIME_DIR`, which service that socket starts; where that service is
  not active, the lane writes nothing and the cell is left out. The socket's
  own unit was chosen over a pid file or a process scan, which differ per
  daemon and setup. Without systemd, on macOS, for a docker context, a TCP or
  ssh endpoint, or local podman (no daemon) the count is as before. The check
  runs inside the lane, in the background: two `systemctl` calls where a
  socket is found, not measured. `header`'s
  `test_identity_leaves_a_sleeping_socket_unconnected` runs a stub systemctl
  whose service is inactive and then active: docker never runs in the first,
  and is counted in the second.
- **Ticks when:** a login on the rootless docker behind
  `docker-proxy.socket`, with this header, leaves `docker-proxy.service`
  inactive until docker is first used. The `header` suite passed over it on
  2026-12-13.

### 16. The suites' pipes into `grep -q`, for shellcheck 0.12.0 (M)

shellcheck 0.12.0 adds two warnings: SC2337, for a `grep -q` that reads a pipe
under `pipefail`, and SC2336, for `cp -r`. Over this tree on 2026-12-15 it
reported 135 of the first, all under `tests/` in 30 files, and 3 of the
second, where 0.11.0, the pin, reports none of them; no other new check fired.
The pin moves with the shared CI files' sync, and that pull request fails the
lint group while any is left.

Each of those pipes is now spelled as [SYNTAX.md](SYNTAX.md)'s row has it, and
the three copies are `cp -R`; with shellcheck 0.12.0 on `PATH`, the fast, ci,
lint and bench groups passed over that on 2026-12-15.

Since that run, `drift`'s pipe check takes in `tests/`, so the 14 lines of
quoted probes a target's shell runs are respelled too, in `packaging/repo`,
`common/rc`, `config/alias_fallthrough`, `targets/framework` and
`targets/ssh_keep`; and its case-reasons scan reads a dropped pipe into
`grep pat >/dev/null` as it read one into `grep -q`.

- **Left:** the lint group over the `drift` change, and the e2e group over
  the three respelled suites it holds (`repo`, `framework`, `ssh_keep`).
- **Ticks when:** the lint group passes with shellcheck 0.12.0 on `PATH`, and
  each suite touched passes.

## On hold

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

- **Fewer scanners.** The six stay as they are: dependency review blocks a
  new dependency with a high advisory at the PR, and the image scan, the link
  check and the tool-versions report each opened issues that were acted on.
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
