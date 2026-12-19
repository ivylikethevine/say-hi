# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

- **Verified:** `tests/check.sh --fast`, actionlint, and the fast, lint and
  bench groups pass, none skipped, with shellcheck 0.12.0 and shfmt 3.15.0,
  and the ci group did before the two changes below; `ssh_keep` passes over
  `common/keep.sh`, and `header` over 14. The packages' GPG key is at rest as [RELEASING.md](RELEASING.md) has it: a
  restore from the offline copy verifies against `packaging/gpg/say-hi.asc`,
  the everyday keyring lists no secret key (the maintainer's own check, which
  no session can read), and RELEASING.md's two GPG blocks, run with a probe
  identity, leave no keyring or probe key behind. CI's macOS runner has
  `/usr/bin/nano` as a link beside `/usr/bin/pico`.
- **Not done or not run:** 14 waits on a real login; 2 on the 1.0.0 tag; 4
  to 6 on an upstream account or review. Not recorded as run: the ci group
  over the stall guard's KILL fix and the drop of a held tree with no watcher
  (`common/core.sh`, `load.sh`). Not run here: the e2e and backends groups
  over the shfmt 3.15.0 reformat, `_hi_signal` and `scripts/rc.sh`'s
  `_hi_rc_parts`; the `podman`, `nerdctl` and `nomad` suites, over a session's login zsh
  included; a connect on from a session to a second target. Run only by CI's
  jobs on their platforms: the BSD line of `.github/scripts/bsd_loopback.sh`,
  and `_hi_signal`'s `ps` reads (macOS, the BSDs) and Git Bash `/proc` read.
  Run only by a tape render: the fixtures' nomad stop. Not measured on a Mac:
  that a login zsh there puts Homebrew's nano first, and `nano` and `$EDITOR`
  through `common/nano.sh` in a real session.
- **Open questions:** when the 1.0.0 tag is cut, and whether 2 lands before
  it.

## Order of work

- 14, once a real login shows it.
- 2, with the 1.0.0 tag.
- 4, 5 and 6 after it, each when its upstream allows.

## Now

### 14. The header's container count wakes a socket-activated daemon (S)

With `containers` in `_HI_HEADER_ORDER`, `common/header.sh`'s probe runs
`<cli> container ls -q` at every shell's start. Where the daemon starts on its
socket's first connection (systemd's `docker.socket`, a rootless daemon behind
a relay socket, podman's socket), that probe is the connection: the daemon
runs from the first terminal of a login, with no container to count, as a
rootless docker did in the second a login's first terminal opened.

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
  `docker-proxy.socket`, with this header (v0.9.1 or later), leaves
  `docker-proxy.service` inactive until docker is first used.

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
- **A shfmt bump without its reformat.** shfmt 3.14.1 and 3.15.0 share no
  format for eleven files (`tests/scratch/shfmt_two_pins.sh`), so a bump
  lands with the tree's reformat in the same change.

## Done

Finished entries are the _From the roadmap_ list at the top of
[CHANGELOG.md](CHANGELOG.md).
