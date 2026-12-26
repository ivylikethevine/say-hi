# Changelog

What changed for someone using hi, a sentence each. Each release's page on
[the releases page](https://github.com/ivylikethevine/say-hi/releases) lists the
sentences this file gained since the release before it, beside its pull
requests' notes ([RELEASING.md](RELEASING.md#cutting-a-release)); a new one goes
in the list below, and nothing else is ever done to this file.

## Since 0.8.0

- On a Mac target, `nano` in a session opens the file you name: hi no longer puts its `--rcfile` alias on macOS's `/usr/bin/nano`, which is pico and took your nanorc for the file, and still does on a nano ahead of it on `$PATH`.
- A session's zsh is a login shell, so a target's `~/.zprofile` and `~/.zlogin` are read as an ssh login reads them, and Homebrew's tools come ahead of macOS's own.
- A `hi` typed in a session, and the target it connects on to, show the version of the checkout the first connect came from, in place of `unknown`.
- The seven test and package-build base images behind upstream move to rebuilt ones, five of them closing fixable high and critical CVEs, and CI's bashcov and four of its actions move to current releases.
- A pull request into `main` takes nine fewer CI runners, and the Debian and Ubuntu test and package-build images move to rebuilt bases that close the fixable high and critical CVEs the scan found in them.
- The package check no longer warns about `exa`, which eza installs beside itself for compatibility.
- A published release can no longer be changed: its tag and assets are fixed once it is out, and GitHub attests them.
- CI installs every pinned tool through one action, so each job makes one cache round trip for all of its tools.
- The repo-consistency lints (`drift` and `drift_docs`) are a Go program that reads bash with a bash parser, so the lint group needs Go, which `mise install` brings, and skips them without it.

From the roadmap:

- `hi --keep` passes over a tmux before 2.1 and a zellij before 0.40.1, which lack the exact session names and `list-clients` it uses, to the next multiplexer the target has.

- The compatibility matrix names the version each remaining plugin tool first takes hi's wiring from (neovim 0.5.0, lazygit 0.30, micro 2.0.0, zoxide 0.2.0), every release in support ships one at or past it, and starship, direnv and mise need none.

- The compatibility matrix names lsd 1.0.0, whose `custom` color option reads `colors.yaml`, as the release the `lsd` plugin's colors need.
- Under `_HI_SUDO_ALIAS=1`, `doas` keeps an alias's flags as `sudo` does, in bash, zsh and fish, where `doas` stands in for `sudo`.
- The header's `ip` cell hides the bridges of VirtualBox, VMware, LXC, multipass and waydroid, a kubernetes node's (flannel, Calico, Cilium, kube-proxy's IPVS), and macOS's for its VMs, as it hid docker's and libvirt's.
- The header's `ip` cell finds an `ip` in `/usr/sbin` or `/sbin` that a login's `$PATH` leaves out, where it showed `IP: ?`.
- A session finds a shell or an editor in `~/.local/bin`, `~/.cargo/bin`, a Nix profile, `/snap/bin` or your login shell's own directory, which the `$PATH` of a command over ssh leaves out, and keeps them at the end of its `$PATH`.
- hi's lines in your rc files and `settings.sh` stay its own after shfmt has run over them: an install and `hi --doctor` read a realigned or split line as current, and an uninstall takes a split one whole, the macOS `~/.bash_profile` lines included.
- A session that holds its tree and drops before its watcher started takes the tree with it, where it was left on the target under a claim naming no watcher.
- A session's exit, the test harness and the dev scripts signal a process only while it is still theirs: `_hi_signal` refuses a target of 1 or below and a number some other process has since taken, and the tape fixtures' `pkill -f` is gone.
- The tree is in shfmt 3.15.0's format, the pin the shared CI files brought: eleven files re-indent the lines under a `\`, a `|` or a `|| {`, whitespace alone.
- No pipe ends in `grep -q` any more, in the suites, the workflows' `run:` blocks or the two lines `hi --keep` sends a target: each reads `grep … >/dev/null`, as shellcheck 0.12.0 asks under `pipefail`, and `drift` holds the suites to it as it held the shipped tree.
- Under `_HI_SUDO_ALIAS=1`, fish's `sudo` runs a function as root with sudo's reset environment, as bash's and zsh's alias do, and no longer with every variable of the session.
- The harden-runner check of the workflows takes no step before harden-runner, now that the shared CI files carry none.
- CI no longer reruns a run whose job hit a time limit: `rerun-timeouts.yml` is gone, and a slow job is fixed in code.
- A fact the docs stated in several places has one home the others link: the session shell's order in [COMPATIBILITY.md](COMPATIBILITY.md#the-shell-you-end-up-in), the shell hooks that ship in [INTEGRATIONS.md](INTEGRATIONS.md#shell-hooks-of-your-own), the include rule and the `--print-rc` advice in [SETTINGS.md](SETTINGS.md#the-editor-rcs-come-from-where-you-keep-them), each channel's tree path in [PACKAGING.md](PACKAGING.md#packaged-installs), and that an install on a target is never read in [SECURITY.md](SECURITY.md#footprint-and-cleanup-on-the-target).
- TESTING.md, SUPPORT.md, CONTRIBUTING.md, RELEASING.md, SYNTAX.md, PACKAGING.md and five GLOSSARY.md entries say each thing once, and `man hi` says what `--dry-run` does once, above the local commands.
- The kept-session rows of [SETTINGS.md](SETTINGS.md#every-setting)'s table sit together, so the `settings.sh` that `hi --configure` writes lists `_HI_KEEP` after `_HI_PLAIN`; six links in the docs land on their section.
- The packages' GPG key is at rest: its one copy outside `GPG_SIGNING_KEY` is the export under a passphrase, kept offline, a restore from it verified against `packaging/gpg/say-hi.asc`, and no keyring a maintainer works in holds the secret key ([RELEASING.md](RELEASING.md#package-repository)).
- Six passages of the docs moved to the doc that owns them: the seven places a new backend touches to [CONTRIBUTING.md](CONTRIBUTING.md#a-new-backend), that `hi` chains from a session to [HOW-IT-WORKS.md](HOW-IT-WORKS.md), what `release.yml` reads from the `minisign` line to [RELEASING.md](RELEASING.md#the-release-environment), and the declined bash 4 floor to [SUPPORT.md](SUPPORT.md#already-turned-down).
- `nano` in a session, and `$EDITOR` where nano is the editor, pick their nano as they run: the first on `$PATH` that is no link to pico, on your nanorc, so a Homebrew nano behind macOS's own is the one that starts, and with pico alone you get it on the file you name.
- [RELEASING.md](RELEASING.md#package-repository) makes the packages' GPG key in a keyring of its own, removed with its agent once the key is exported, so no secret key stays in `~/.gnupg` and an everyday agent that refuses a loopback pinentry is no bar.
- The five dev tools in standing use (`bsd_vm.sh`, `run_cases.sh`, `shard_costs.sh`, `trace_volume.sh`, `trace_sweep.sh`) moved from `tests/scratch/` to `tests/`, under the lint gate, each with a case in the `test_runner_ci` suite.
- eza's flags are `_HI_EZA_OPTS`, apart from `ls`'s `_HI_LS_OPTS`, so a target with only `ls` never gets flags it refuses; `_HI_EZA_ADD`, `_HI_LS_ADD` and `_HI_BAT_ADD` add flags after hi's in place of an alias in `aliases.sh` that restates them, and a variable such as `TIME_STYLE` rides through a table of your `plugins` that names it.
- [SECURITY.md](SECURITY.md#supported-versions) supports the latest release and the tip of `main`, before 1.0 and after it, with fixes shipped forward and no backports, so no release changes it.
- The apt, rpm and apk repository stays a channel beside the release's own package files, subscribers or none; [PACKAGING.md](PACKAGING.md#install-channels) lists what ships.
- Coverage is measured by bashcov alone: kcov's sweep, its badge, and `tests/coverage.sh` are gone, and `tests/coverage_v2.sh --untested` lists a change's unrun lines.
- Every default and preset 1.0 freezes was checked against its code; the ones that moved during 0.8 are `_HI_IP_HIDE`, from `172.*` to the container and VM bridges' interface names, `_HI_PROMPT_END_ZSH`, from `>` to `%(!.#.>)` so root gets `#`, `_HI_PACKAGES_GROUPS`, from `core useful deprecated` to `core deprecated` with `useful` under the `everything` preset, and `_HI_HEADER_ORDER`, which gains `banner` first and `greeting` last, beside 0.8.0's `balanced` first-install preset and `hi --update`'s signature check.
- `hi --configure` asks which preset to start from, then opens `settings.sh` in your editor, every setting a line of it and one at its default commented, in place of the paged menu; `hi --doctor --help` is a page shorter, and the report no longer lists each non-default toggle
- `hi --add-package`, `--remove-package`, `--add-color` and `--remove-color` are gone: `hi --edit packages` and `hi --edit colors` open your copy of either file, copying the shipped one in first.
- A package row says what it is for with a mark on its name, `"+sudo" = ["doas"]` for required and `"-neofetch" = []` for unwanted, in place of the `[group.required]` and `[group.unwanted]` tables; `hi --install`, `--configure` and `--update` convert a file with those tables, and `hi --doctor` names one.
- The tour's seven stories are a section of [GETTING-STARTED.md](GETTING-STARTED.md#a-tour), and what a session does on a target and where a package puts its files moved from FILES.md to [HOW-IT-WORKS.md](HOW-IT-WORKS.md#what-a-session-does-on-a-target) and [PACKAGING.md](PACKAGING.md#packaged-installs).
- The 24-bit scheme and the package check's ramp move from `settings.sh` into the colors file, as a `[scheme]` table (`colors`, and an optional `packages` row for the check) and a `[palette]` table (`installed` and `missing`); `_HI_COLOR_SCHEME` and `_HI_PACKAGES_PALETTE` lines in `settings.sh` are no longer read, and `hi --doctor` names them.
- The `configs` preset is gone, leaving `everything`, `balanced`, `minimal` and `lean`: `minimal` with `_HI_DISABLE_PROMPT=1` and the editors out of `_HI_PLUGINS_OFF` answers what it did.
- nomad, nerdctl and finch stay as backends: one that fits hi's model this cheaply is kept, since hi's point is the same session on every host ([COMPATIBILITY.md](COMPATIBILITY.md#what-a-yes-costs)).
- The banner and the `hi loaded:` greeting are the `banner` and `greeting` words of `_HI_HEADER_ORDER`, in place of `_HI_DISABLE_BANNER` and `_HI_DISABLE_GREETING`; `hi --configure`, `--install` and `--update` add both words to an order you set, less one you had switched off.
- The 1.x contract leaves out the six test levers SETTINGS.md lists under _Not settings_ (`_HI_TARGETS_TTL`, `_HI_PROBE_TIMEOUT` and the rest), so they keep their names and may change in a minor.
- The styled tool aliases take two settings, `_HI_LS_OPTS` and `_HI_BAT_OPTS`: `_HI_EZA_OPTS` folds into `_HI_LS_OPTS`, and `_HI_CAT_BIN`, `_HI_BAT_BIN` and `_HI_LS_BIN` are no longer settings, only values your `aliases.sh` can read.
- The four `_HI_SYMBOL_*` settings are gone: `hi <TAB>` always shows the shipped backend glyphs, or their ASCII stand-ins.
- The eleven scratch scripts nothing named are gone from the repository.
- The README opens with the pitch, the sixty-second install, and a GIF of a 502 fixed on a web host with the aliases and vimrc that ride in; the seven stories moved to [TOUR.md](GETTING-STARTED.md#a-tour).
- Every release's source tarball carries `CHANGELOG.md`.
- A signed tag on `main` is all a release needs: its page's list is built when it publishes, and `CHANGELOG.md` can no longer refuse it.
- The target side is measured on a Pi-class box, simulated by holding the target to an eighth of one core: a cold connect reaches its prompt in 559 ms there, against 272 ms at a full core, and hi's share of it is 390 ms against 140 ms.
- A connect from a git checkout no longer runs `git describe` each time: the version it sends is kept in `.git/hi-version` until a commit, a checkout, a tag, or the index changes it.
- A scripted `hi host cmd`, with stdin off a terminal, opens its session while the script is still landing, as a terminal's connect does.
- A bash session's greeting no longer reads as an error: `bash today` in bright blue, with no red and no frown.
- A host's tag is read from ssh's own `Tag` keyword (OpenSSH 9.4) where its block has no `# Tags:` line: it colors by its `hosttag` and `usertag` rows, reads its `settings.<tag>.sh`, rides to the next hop, and `hi --add-tag` and `hi --doctor <host>` say when a tag comes from one.
- A fish rc block printed when hi's floor was fish 3.4 still reads as wired, so `hi --install` leaves it alone and `hi --doctor` stays green.
- An `$EDITOR` or `$VISUAL` in your `aliases.sh` naming the editor hi chose keeps hi's flags on a target, so `git commit` there starts it with the config hi carried.
- The docs now say that an overlay plugin naming no `files` leaves the shipped plugin's files riding, and that an `export` in `aliases.sh` or an extension reaches child processes unless it is a `_HI_*` name.
- Closing a kept tmux session ends the connection even where your `tmux.conf` sets `detach-on-destroy off` and the target has another session, which that setting would otherwise move you to.
- A session starts five fewer processes on a Linux target, reading what `uname` and `nproc` answered from `/proc` where it can.
- The kept-session suite ends a session by the test user's listed PIDs, through a helper that refuses a target of 1 or below, where it signalled every process of the account with `kill -9 -1`.

## 0.8.0 - 2026-10-26

- Connecting is faster. hi opens the session while its files are still on the way, starts ssh's handshake as soon as it knows the target, and sends 65 KB instead of 82 KB; a cold connect takes about half as long on a fast link, and about 0.4 s less over a 150 ms one.
- `hi user@host` goes straight to ssh, without first asking docker, podman, or kubectl whether the name is theirs.
- A first install defaults to the `balanced` preset: a shorter package check, and your own machine's shell left as it is. `hi --configure --preset everything` brings back the old defaults.
- `hi --update` moves only to a release tag signed by a key the checkout trusts. `_HI_UPDATE_UNSIGNED=1` allows an unsigned one, and replaces `_HI_UPDATE_SIGNED`.
- kitty, ghostty, and other terminals with a `TERM` of their own keep it on any target that has `tic`, so styled underlines and the kitty keyboard protocol work there; other targets still get `xterm-256color`.
- On a target whose locale cannot count multibyte characters, the session gets a UTF-8 locale the target has, or hi's ASCII glyphs where it has none, so the header and prompt no longer wrap.
- A target whose `tar` cannot read gzip is named as the reason, and you get the host's own session.
- A fish session needs fish 3.3 or newer; an older fish gets a one-line notice and the next shell down.
