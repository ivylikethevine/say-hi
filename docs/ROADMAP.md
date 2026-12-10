# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

As of 2026-12-10, branch `dev`.

- v0.8.9 is out (2026-11-29), from a commit CI passed.
- 10, nano chosen when it runs, can start here. 8, the packages' GPG key at
  rest, has its RELEASING.md half written and waits on a restore only the
  maintainer's own keys can make. Every other entry waits on something
  outside this checkout: the shared CI files' batch (1), the 1.0.0 tag (2),
  or an upstream account or review (4 to 6).
- CI passed on `main` on 2026-12-09, its container suites on the repinned test
  images, and the coverage sweep the same day on the moved actions and bashcov
  4.0.3.
- The fast, ci, lint and bench groups passed here on 2026-12-10 over the
  uncommitted tree (16CPU/60GB): 64 suites and 2611 cases, 383 lint checks,
  and the bench group's 10, the cases for the five dev tools, nano's alias
  and zsh's login files among them.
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
- Not measured on a Mac: that its `/usr/bin/nano` is the link to pico, and
  that a login zsh there puts Homebrew's nano first.
- Open work that is no entry here: the 22 unticked items of
  [the simplify pass](plans/simplify-pass.md), which is paused.
- Open question: when the 1.0.0 tag is cut, and whether 2 lands before it.

## Order of work

- 10, which nothing blocks.
- 8, at the maintainer's next sitting with the key.
- 1, once the shared CI files' batch drops `rerun-timeouts.yml`.
- 2, with the 1.0.0 tag.
- 4, 5 and 6 after it, each when its upstream allows.

## Now

### 8. The packages' GPG key at rest (S)

[RELEASING.md](RELEASING.md)'s _The GPG key at rest_ says where the one copy
outside `GPG_SIGNING_KEY` is, how it is protected, and how it is restored to
rotate or export again. A key made by the commands before it still sits in
the everyday keyring, with no offline copy.

- **Do:** export that key, make its offline copy as _Setting it up, once_
  does, run the restore to `gpgv`'s exit 0, then delete the unprotected export
  and the key in the everyday keyring.
- **Ticks when:** a restore from the offline copy has verified against
  `packaging/gpg/say-hi.asc`, and no keyring a maintainer works in lists the
  secret key.

### 10. nano is chosen when it runs (S)

A Mac's `/usr/bin/nano` is pico, which takes `--rcfile`'s path as the file to
edit. The alias is kept off it at each shell's start, at one `grep` a shell,
so a shell that finds pico first gets it bare, and `$EDITOR`, built in the
bootloader, never carries the nanorc there, a Homebrew nano further along
`$PATH` or not.

- **Do:** a POSIX `common/nano.sh` of about 15 lines, as `common/mux.sh` is
  for the multiplexers: on each call, the first `nano` on `$PATH` that is no
  link to pico, with `--rcfile`, else the one there is, bare. nano's alias and
  the three editor variables name it, and `scripts/pack.sh`'s two fixed-path
  lines go.
- **Ticks when:** with a pico link ahead of a nano on `$PATH`, `nano` and
  `$EDITOR` both start that nano on the carried nanorc, in a case that runs
  on Linux, and both payload budgets hold.

## On hold

### 1. Fewer workflows (S)

`rerun-timeouts.yml` retries hung jobs, where the rule is to fix a slow job in
code. It is a shared CI file, so it is cut in that batch, once the stuck runners
it retries are fixed upstream and the workaround for them is gone. The six
scanners stay as they are: dependency review blocks a new dependency with a high
advisory at the PR, and the image scan, the link check and the tool-versions
report each opened issues that were acted on.

- **Do:** delete the workflow in that batch, with its line in CONTRIBUTING.md's
  _What CI runs_.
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

## Decisions

What was weighed and not shipped lives with its subject:
[COMPATIBILITY.md](COMPATIBILITY.md) for targets, OSes and shells, and
[RELEASING.md](RELEASING.md#channels-weighed-and-not-shipped) for channels.
Decided against, with no subject doc of their own:

- **A CI suite for finch.** `setup-backends` does not install finch, so its
  suite would be a row that always reads SKIPPED. Its apt package comes from
  AWS's own repository; the distributions' package named finch is another
  program.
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
