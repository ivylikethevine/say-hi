# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

As of 2026-11-29, branch `dev`.

- v0.8.8 is out (2026-11-26), from a commit CI passed.
- 7 and 8, the packages' GPG key, can start here. Every other entry waits on
  something outside this checkout: the shared CI files' batch (1), the 1.0.0 tag
  (2), or an upstream account or review (4 to 6).
- Not run: the suites over the session tree's `hi.version`, a connect on from a
  session to a second target, the container suites on the repinned test images,
  and CI on the moved actions and bashcov 4.0.3.
- Open work that is no entry here: the unticked items of
  [the simplify pass](plans/simplify-pass.md).
- Open question: when the 1.0.0 tag is cut, and whether 2 lands before it.

## Order of work

- 7, then 8, which restores into the keyring 7 describes.
- 1, once the shared CI files' batch drops `rerun-timeouts.yml`.
- 2, with the 1.0.0 tag.
- 4, 5 and 6 after it, each when its upstream allows.
- 9, any time: nothing waits on it.

## Now

### 7. The packages' GPG key is made outside the everyday keyring (S)

[RELEASING.md](RELEASING.md)'s _Setting it up, once_ makes the key in the
default keyring with `--passphrase ''`, so the secret key stays there
unprotected after the export, and a gpg-agent set to
`no-allow-loopback-pinentry` refuses the command.

- **Do:** make and export the key under a throwaway `GNUPGHOME` (`mktemp -d`),
  removed once `say-hi.gpg.key` and `packaging/gpg/say-hi.asc` are written.
- **Ticks when:** the documented commands leave no secret key in `~/.gnupg`, and
  run where the everyday agent takes no loopback pinentry.

### 8. The packages' GPG key at rest (S)

The runner's copy, `GPG_SIGNING_KEY`, has no passphrase because nothing there
can type one. RELEASING.md says nothing of any other copy: where one is kept,
how it is protected, or how it comes back for a rotation.

- **Do:** write that the one copy outside the secret is offline and under a
  passphrase, that a keyring a maintainer works in holds none, and how it is
  restored into a throwaway `GNUPGHOME` to rotate or export again. A restore is
  tried, its signature verified against `packaging/gpg/say-hi.asc`, before any
  other copy is removed.
- **Ticks when:** those steps are in RELEASING.md, and a restore from the
  offline copy has verified against the committed public key.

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

### 9. Dev tools in standing use leave `tests/scratch/` (S)

`tests/scratch/` is for one-offs, and five scripts there are named as tools:
`shard_costs.sh` by `tests/test_runner.sh` and its harness test, and
`bsd_vm.sh`, `run_cases.sh`, `trace_volume.sh` and `trace_sweep.sh` by
[TESTING.md](TESTING.md).

- **Do:** move them to `tests/`, with every mention, and give each a case
  where one runs without a VM or a CI run's data.
- **Ticks when:** nothing outside `tests/scratch/` names a file in it.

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
