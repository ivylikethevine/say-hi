# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

As of 2026-11-29, branch `dev`.

- v0.8.8 is out (2026-11-26), from a commit CI passed.
- Every entry waits on something outside this checkout: the shared CI files'
  batch (1), the 1.0.0 tag (2), or an upstream account or review (4 to 6).
- Not run: the suites over the session tree's `hi.version`, a connect on from a
  session to a second target, the container suites on the repinned test images,
  and CI on the moved actions and bashcov 4.0.3.
- Open work that is no entry here: the unticked items of
  [the simplify pass](plans/simplify-pass.md).
- Open question: when the 1.0.0 tag is cut, and whether 2 lands before it.

## Order of work

- 1, once the shared CI files' batch drops `rerun-timeouts.yml`.
- 2, with the 1.0.0 tag.
- 4, 5 and 6 after it, each when its upstream allows.

## Now

Nothing that can start in this checkout.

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

Nothing beyond the stages above.

## Decisions

What was weighed and not shipped lives with its subject:
[COMPATIBILITY.md](COMPATIBILITY.md) for targets, OSes and shells, and
[RELEASING.md](RELEASING.md#channels-weighed-and-not-shipped) for channels.

## Done

Finished entries are the _From the roadmap_ list at the top of
[CHANGELOG.md](CHANGELOG.md).
