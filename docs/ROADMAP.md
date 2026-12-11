# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

As of 2026-12-10, branch `dev`.

- v0.8.9 is out (2026-11-29), from a commit CI passed.
- 8, the packages' GPG key at rest, has its RELEASING.md half written and
  waits on a restore only the maintainer's own keys can make. 1, 2 and 4 to 6
  wait on something outside this checkout: the shared CI files' batch (1),
  the 1.0.0 tag (2), or an upstream account or review (4 to 6).
- A review of `docs/` the same day (22 docs; `docs/tapes/` and `docs/plans/`
  left out) had its first fifteen findings applied; 9 to 12 hold the rest,
  each line undecided. The fast and lint groups passed over those edits on
  2026-12-11 (16CPU/60GB): 58 suites and 2416 cases, 385 lint checks.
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
- Open questions: when the 1.0.0 tag is cut, and whether 2 lands before it;
  which lines of 9 to 12 are applied.

## Order of work

- 8, at the maintainer's next sitting with the key.
- 9 to 12, each line once it is decided.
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

9 to 12 are what a review of `docs/` found and nobody has decided on. Each
line is as the review reported it, and is checked against its files before
it is applied.

### 9. Docs: one home for a fact stated in several (M)

- **9a.** The overlay's lookup order: [GLOSSARY.md](GLOSSARY.md)'s HI.61 and
  SETTINGS.md keep it; CONTRIBUTING.md, FILES.md and INTEGRATIONS.md link.
- **9b.** Shell hooks: SETTINGS.md keeps the `plugins` keys, once, and
  INTEGRATIONS.md which hooks ship and why they are off; SETTINGS.md's second
  list of the default-off plugins goes.
- **9c.** The session shell's order: HOW-IT-WORKS.md and ALTERNATIVES.md link
  COMPATIBILITY.md's _The shell you end up in_.
- **9d.** HI.07's opt-in mechanics in CONTRIBUTING.md's _What 1.x will not
  break_ become a citation, the new-toggle checklist moves to _What a review
  will bounce on_, and TESTING.md's copy of the drift rule is trimmed.
- **9e.** The shfmt, prettier and `npm ci` fixes: TESTING.md's lint gate
  keeps them, CONTRIBUTING.md links.
- **9f.** The twelve tested frameworks: INTEGRATIONS.md says what hi does
  beside them, COMPATIBILITY.md keeps the list.
- **9g.** Each channel's tree path: RELEASING.md's table becomes a link to
  PACKAGING.md's _Packaged installs_.
- **9h.** "An install on the target is never read": SECURITY.md keeps the
  claim and its evidence; PACKAGING.md, SETTINGS.md and ALTERNATIVES.md drop
  the test files and the test function they name.
- **9i.** HI.33's `_HI_HOME` and `_HI_ROOT` definition in CONTRIBUTING.md
  becomes a citation; FILES.md and TESTING.md gain the link.
- **9j.** The `--print-rc` advice: SETTINGS.md keeps it, GETTING-STARTED.md
  and TROUBLESHOOTING.md link.
- **9k.** The include rule: INTEGRATIONS.md's copies for tmux, git and
  neovim link SETTINGS.md's, and readline keeps its `/etc/inputrc` exception.
- **Do:** decide each line, apply the ones kept, and record a declined one
  under Decisions.
- **Ticks when:** no line is undecided.

### 10. Docs: content in the wrong doc or at the wrong level (S)

- **10a.** CONTRIBUTING.md's _Which docs change with what_ and
  [README.md](README.md) send a kept-session change to HOW-IT-WORKS.md; the
  content and every link to it are INTEGRATIONS.md's _Terminal multiplexers_.
- **10b.** PACKAGING.md warns its reader that `release.yml` reads the
  `minisign` line: the constraint moves to RELEASING.md, and a comment above
  the code block stays.
- **10c.** COMPATIBILITY.md's _What a "yes" costs_ and SUPPORT.md's _Already
  turned down_ name internal functions: the reasons stay, the names go.
- **10d.** The declined bash 4 floor in COMPATIBILITY.md moves to SUPPORT.md's
  _Already turned down_.
- **10e.** TESTING.md's _Relaying_ holds the one statement that the bash-less
  container fallback cannot relay: it moves to HOW-IT-WORKS.md, and
  _Local-only_ is cut to its contributor fact.
- **10f.** COMPATIBILITY.md's sentence on which diffs run the workflows
  becomes a link to CONTRIBUTING.md's _What CI runs_.
- **Do:** as 9.
- **Ticks when:** no line is undecided.

### 11. Docs: wording inside one file (M)

- **11a.** TESTING.md states four rules twice: one suite at a time, lint
  checks 28 to 30, netem, the pinned caps.
- **11b.** TESTING.md's intro, its tree-mismatch aside, a "was 30s" that is
  now 60s, and the `_hi_run_said` sentence are rewritten plainly.
- **11c.** SUPPORT.md says twice what _Already turned down_ is for, with
  narrated history, and its prezto and plugin-manager entries double their
  reasons.
- **11d.** GLOSSARY.md's HI.19, HI.33, HI.39, HI.51 and HI.60 carry history
  and a user recipe, and a stray rule sits above HI.67.
- **11e.** `hi.1` repeats the `--dry-run` sentence under four flags: once, in
  the local commands' preamble.
- **11f.** SYNTAX.md: a legend that restates its column names, two rows
  repeated from earlier tables, and a clause that restates _Caught by_.
- **11g.** PACKAGING.md's intro repeats each subsection's opening command,
  and one "below" points at the next heading.
- **11h.** CONTRIBUTING.md: two repeats, the tangled "Enforced" sentence, and
  the harden-runner sentence flattened with every job kept.
- **11i.** RELEASING.md: three facts about the secrets stated twice, a "now",
  and a paragraph split in two.
- **11j.** A repeated clause, history framing or meta-commentary in
  SETTINGS.md's _Configuring_, TROUBLESHOOTING.md's older-block entry,
  SECURITY.md's _Assurance case_ and GOVERNANCE.md's intro.
- **Do:** as 9; a line applied nets fewer lines than it found.
- **Ticks when:** no line is undecided.

### 12. Docs: links, and text written from a shipped file (S)

- **12a.** Six links land on a whole doc where its section has an anchor, in
  GETTING-STARTED.md, SETTINGS.md, COMPATIBILITY.md, CONTRIBUTING.md (two)
  and SECURITY.md.
- **12b.** The kept-session rows of SETTINGS.md's _Every setting_ are split
  by two others. The table is written from `scripts/settings`, so grouping
  them also reorders the `settings.sh` that `hi --configure` writes.
- **12c.** USAGE.md's `--keep` line reaches the behavior in two hops; a
  direct link needs the docs plugin's template to take a second one.
- **12d.** The `_HI_TRUECOLOR` row links COLORS.md whole; its text is
  `scripts/settings`'s.
- **12e.** The root README repeats COMPATIBILITY.md's _What hi needs_, and
  the root `CLAUDE.md` CONTRIBUTING.md's rule for CHANGELOG.md.
- **Do:** as 9.
- **Ticks when:** no line is undecided.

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
