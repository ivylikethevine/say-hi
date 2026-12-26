# Roadmap

The features and changes left to build; nothing here is parked or descoped.
Once its **Ticks when** holds, an entry leaves as one sentence for the top list
of [CHANGELOG.md](CHANGELOG.md). What a release waits on is
[Release Stages](#release-stages).

## Where it stands

- **Verified:** `tests/check.sh --fast`, actionlint, and the fast, ci, lint
  and bench groups pass, none skipped, with shellcheck 0.12.0 and shfmt
  3.15.0; `ssh_oldest` passes on its Rocky 8, Ubuntu 22.04 and Leap 16.0
  images, 34 cases, and `ssh_disconnect` over `hi-test-sshd`'s label;
  `aliases` passes on FreeBSD 15.1 (`tests/bsd_vm.sh`) under bash and zsh,
  where it holds `ls` to `--color=auto`;
  `ssh_keep` passes over `common/keep.sh`, and `header` over 14. The packages' GPG key is at rest as
  [RELEASING.md](RELEASING.md) has it: a restore from the offline copy
  verifies against `packaging/gpg/say-hi.asc`,
  the everyday keyring lists no secret key (the maintainer's own check, which
  no session can read), and RELEASING.md's two GPG blocks, run with a probe
  identity, leave no keyring or probe key behind. CI's macOS runner has
  `/usr/bin/nano` as a link beside `/usr/bin/pico`.
- **Not done or not run:** 14 waits on a real login; 16 on an Apple silicon
  Mac target; 22 on a real Mac and a `fedora` container; 23 on a target
  opening on a carried theme; 24 to 26 on a target; 21 on a macOS before 12;
  27 to 29 are researched, not started; 30 is decided, not
  built; 31 on an fzf 0.44 target; 32 on a RHEL 8 target; 33 on a target with
  an eza before 0.19.2; 34 on CI's e2e shards; 38 is researched, not started;
  39 to 41 are not started; 42 and 43 wait on a decision; 2 on the 1.0.0 tag;
  4 to 6 on an upstream account or review. Not run: any CI run over the
  walk, the schedule, the profile and the packaging-smoke changes of `ci.yml`
  and `release.yml`, or over the `sshd-image` cache. Not run here: the e2e and backends groups over the shfmt 3.15.0
  reformat, `_hi_signal`, `scripts/rc.sh`'s `_hi_rc_parts` and `load.sh`'s
  `_hi_path_extend`; the `podman`, `nerdctl` and `nomad` suites, over a
  session's login zsh included; a connect on from a session to a second
  target. Run only by CI's jobs on their platforms: the BSD line of `.github/scripts/bsd_loopback.sh`,
  and `_hi_signal`'s `ps` reads (macOS, the BSDs) and Git Bash `/proc` read.
  Run only by a tape render: the fixtures' nomad stop. Not measured on a Mac:
  that a login zsh there puts Homebrew's nano first, and `nano` and `$EDITOR`
  through `common/nano.sh` in a real session.
- **Open questions:** when the 1.0.0 tag is cut, and whether 2 lands before
  it.

## Order of work

- 40 and 41, which wait on nothing.
- 34, once CI's e2e shards pass it.
- 24, 25 and 26, once a target opens each tool on a carried config; 23, once a target opens on a carried theme; 21, once a macOS before 12 shows it.
- 31 and 32 once a target shows each, then 33 once a target shows it, then 39 and 38.
- 30, then 27, 29 and 28.
- 42 and 43, once one CI run's build and step times are read.
- 16 and 22, once a Mac target shows them; 14, once a real login shows it.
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

### 16. A Mac target's Homebrew shell is the session's (S)

`load.sh`'s `_hi_session_shell` looks for each shell with `command -v` on the
`$PATH` an ssh command gets: sshd's, plus what `/etc/profile` and a bash login
file add. On Apple silicon none of them names `/opt/homebrew/bin`, whose
`shellenv` line is a `.zprofile`'s or a `config.fish`'s, so a login fish from
Homebrew is passed over for `/bin/zsh`, a Homebrew bash 5 for `/bin/bash` 3.2,
Homebrew's nvim, hx and micro for `$EDITOR`, and the header's package check
likely reads Homebrew's tools as missing. CI's macOS target row is a bash 3.2
Linux container, so no suite met a real Mac target.

- **Done, unticked:** `load.sh`'s `_hi_path_extend` runs after the profile
  chain and before every lookup: the login shell's own directory, from an
  absolute `$SHELL`, then Homebrew's prefixes and a user's own tool
  directories, each where it exists and is not on `$PATH`, go at its end,
  ahead of the overlay's `bin/`. The session shell and `hi <target> <cmd>`
  inherit them. `load`'s `test_session_shell_finds_the_login_shell_off_path`
  passes; no real Mac target has run it.
- **Ticks when:** an Apple silicon Mac whose login shell is Homebrew's fish
  lands in fish under `hi`, with `$EDITOR` on a Homebrew editor where that is
  the first one there.

### 21. ls colors where only -G does (S)

`_HI_LS_OPTS` tried `--color=auto` alone (`common/aliases.sh`), so an `ls` that
colors only with `-G` got none. GNU's `-G` is "no group", so it is tried only
after `--color` fails, and only on Darwin.

- **Found:** FreeBSD's `ls` took `--color=when` in 12.0 (its release notes;
  review D16741), and its man page now has `-G` as `--color=auto` with
  `CLICOLOR` set, so the existing probe likely colors on every supported
  FreeBSD already. Apple's `ls` takes `--color` from macOS 12: `ls/ls.c` in
  apple-oss-distributions/file_cmds has its `COLOR_OPT` at
  `file_cmds-352.40.6`, which macOS 12.1 ships, and not at
  `file_cmds-321.40.3` (macOS 11). OpenBSD's `ls` has no color. What is left
  is macOS 11 and older, which Apple no longer patches.
- **Done, unticked:** `common/aliases.sh` takes `--color=auto` where `ls`
  takes it, else `-G` on Darwin, else neither, a rung for sh, bash and zsh
  and one for fish; `uname` is asked only where `--color` failed.
  `alias_fallthrough`'s `run_ls_color_test` holds the three outcomes over a
  stub `ls` and `uname` in each shell, and `aliases`' `_hi_test_ls_color`
  holds `$_HI_LS_OPTS` to what the machine's own `ls` takes, and to
  `--color=auto` on FreeBSD, where it passes on 15.1 under bash and zsh. No
  macOS before 12 has listed with `-G`.
- **Ticks when:** the `ls` alias colors on FreeBSD and on a macOS whose `ls`
  takes `-G` alone, and leaves GNU's alone.

### 22. Package rows that warn on a stock system are plain rows (S)

`"+gpg"` (useful) warns on every stock Mac, and `"+ping"` and `"+hostname"`
(base) are missing from most container images and from a minimal Fedora or
Arch. Both groups are off by default, so this reaches whoever turns them on.

- **Done, unticked:** `gpg` and `ping` are plain rows, in `config/packages`
  and `docs/packages.example`; `hostname` stays required with `uname` as its
  alternative, which hi names a box by without it, so `base` stays silent.
  `header_check`'s `test_shipped_rows_raise_no_alarm_on_a_stock_box` passes
  for the three rows; no real Mac or `fedora` container has run the check,
  and whether one lacks another of `base`'s required tools is not checked:
  the Fedora container kickstart's package list (Koji's Fedora-Container-Base
  builds hold it) could not be fetched, and older `fedora:latest` Dockerfiles
  install `openssh` themselves.
- **Ticks when:** a stock Mac and a `fedora` container raise no alarm under
  `useful base`.

### 31. fzf takes your options below 0.47 (M)

fzf reads `$FZF_DEFAULT_OPTS_FILE` from 0.47.0, and Ubuntu 22.04 and 24.04
and Debian 12 ship older ones ([COMPAT-MATRIX-V1.md](COMPAT-MATRIX-V1.md)), so
a carried `fzfrc` does nothing there.

- **Done, unticked:** `load.sh`'s `_hi_fzf_opts_inline` asks a target's fzf
  its version once a session, where an `fzfrc` rode, and below 0.47 exports
  the file's lines, comment lines dropped, as `$FZF_DEFAULT_OPTS`, ahead of
  any the target's login files set; an rc that sets the variable later
  replaces it. `load`'s `test_fzf_options_ride_in_the_variable_below_047`
  passes; no fzf 0.44 target has run it.
- **Ticks when:** an fzf 0.44 target runs with a carried `fzfrc`'s options.

### 32. less takes your lesskey below 582 (M)

less reads a lesskey source file from 582, and RHEL 8 (530) and macOS 15
(581.2) ship older ones, so a carried `lesskey` does nothing there. An older
less reads the binary file its own `lesskey` program compiles.

- **Found:** RHEL 8's less 530 package ships `/usr/bin/lesskey`
  (pkgs.org's file list); Apple's less project builds `less` and `lessecho`
  alone (its `project.pbxproj`), so macOS 15 has no `lesskey`; and less 710
  on Arch ships none, so the client cannot compile one either.
- **Done, unticked:** `load.sh`'s `_hi_lesskey_compile`, once a session where
  a `lesskey` rode, asks the target's less its version and, below 582 with
  `lesskey` there, compiles the source to `lesskey.bin` beside it and
  exports `$LESSKEY`; a source the old `lesskey` refuses is left alone.
  `load`'s `test_lesskey_is_compiled_for_a_less_before_582` passes; no RHEL 8
  target has run it.
  macOS 15's system less stays without your bindings.
- **Ticks when:** a key bound in a carried lesskey works in RHEL 8's less.

### 40. A packaged install's header shows its version (S)

A package's version is stamped into `hi.sh`'s `_HI_RELEASE=` line alone
(`packaging/stamp.sh`), which a shell that sources `common/` from its rc file
never reads. There `common/header.sh`'s `_hi_header_version` falls to
`_hi_release_or_describe` (`common/core.sh`), which finds no `.git` and no
`hi.version`, so the version cell reads `unknown` while `hi --version` prints
the stamp, as an Arch install at `/usr/share/say-hi` does.

- **Do:** give the header and `hi --version` one source on every kind of
  tree, with no fork added to a shell's start. A candidate: `stamp.sh` also
  writes the tree's `hi.version`, which `_hi_release_or_describe` already
  reads.
- **Ticks when:** a packaged install's header shows what `hi --version`
  prints, shortened as `_hi_shorten_describe` has it, and a case holds the two
  equal on a stamped tree with no `.git`.

### 41. The connect and disconnect banners keep to the header's width (S)

The `Connected` and `Disconnected` lines of a session often come out many
columns wider than `_HI_MAX_WIDTH`, where the header's rows under them hold to
it. Each continues a line something else began: hi.sh's payload size and
`load.sh`'s times ahead of `Connected`, the tree's size and the session's
length ahead of `Disconnected`, handed to `common/header.sh`'s `banner` as its
prefix.

- **Found:** `banner` fills with `=` to `_hi_draw_width` less the prefix, the
  change count and the label, and never with fewer than four, so a prefix
  that leaves less room runs the line past the width. Whether that floor is
  the cause, or the prefix handed in is shorter than what was printed, is not
  checked.
- **Do:** find which lines overrun and by how much, then draw both banners to
  the width whatever the prefix holds.
- **Ticks when:** a connect and a disconnect line are `_hi_draw_width` columns
  wide at 80 and at a narrower terminal, with a long payload size and a long
  session, and a case holds both.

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

- **Found:** tldr-pages has no `pages/common/hi.md` or `pages/linux/hi.md`
  (GitHub's contents API answers 404), so the name is free; its `pages.hi/`
  is the Hindi translations, not a command.
- **Do:** open the PR against tldr-pages.
- **Ticks when:** merged.

#### 5. Post 1.0: AUR (M)

Registration is closed to new accounts, so `publish-external.yml`'s `aur` job
is written but unexercised.

- **Found:** registration reopened in July 2026, with mandatory email
  verification, and closed again from September over automated sign-ups. The
  AUR's notice says there is no manual queue and asks that nothing retry the
  page by script; a reopening is announced on aur-general and the Arch news
  feed. No date is given.
- **When it reopens:** register, add `AUR_SSH_KEY` as a repository secret, and
  push each package once by hand ([RELEASING.md](RELEASING.md#aur)), then make
  `aur` run from the release itself, with nothing to dispatch.
- **Ticks when:** both packages are live and a release has kept `say-hi`
  current with no human step.

#### 6. Post 1.0: nixpkgs (M)

The flake in this repository is the nix channel until then
([RELEASING.md](RELEASING.md#channels-weighed-and-not-shipped)).

- **Found:** nixpkgs has no `pkgs/by-name/sa/say-hi` (contents API 404). Its
  `pkgs/README.md` puts a new package at
  `pkgs/by-name/<two-letter prefix>/<name>/package.nix`, requires
  `meta.maintainers`, and asks for `meta.mainProgram` as a literal string
  (`"hi"`) where one executable is the main one.
- **Do:** open the package PR against nixpkgs, with a maintainer entry.
- **Ticks when:** merged, and one release's bump has landed through the usual
  update bot or by hand.

## Later

### 23. Helix's themes and micro's colorschemes ride (S)

A theme of your own is a file under `helix/themes/` or `micro/colorschemes/`,
which stay home while the configs that name them ride; kak's colors and
zellij's themes already ride as a directory.

- **Found:** micro reads `*.micro` files from `<ConfigDir>/colorschemes`
  (`internal/config/rtfiles.go`), and `-config-dir` sets `ConfigDir` over
  `MICRO_CONFIG_HOME` and `XDG_CONFIG_HOME` (`config.go`), so the existing
  `flagdir:` wire reaches a `micro/colorschemes/` member as it stands; its
  `syntax/` directory rides the same way. Helix looks for themes in
  `<config dir>/themes`, then each runtime directory's `themes/` (PR 5411),
  and `-c` names the config file alone, so a theme needs the `xdg:` wire
  `languages.toml` already has. Helix's config dir is the `etcetera` crate's
  `choose_base_strategy()`, which is `Xdg` everywhere but Windows, and whose
  `config_dir` takes an absolute `$XDG_CONFIG_HOME` (docs.rs), so the wire
  reaches macOS too.
- **Done, unticked:** `config/plugins` has a `helix/themes/` member on the
  `xdg:` wire and a `micro/colorschemes/` member on micro's own `flagdir:`
  wire, each riding file by file; `payload_home`'s
  `test_helix_themes_and_micro_colorschemes_ride` checks both lists and both
  aliases, and passes. No target's helix or micro has opened on a carried
  theme.
- **Ticks when:** a target's helix and micro open on a theme of your own.

### 24. lsd's config rides (S)

The package check takes lsd as eza's alternative, but no plugin carries its
`config.yaml` and `colors.yaml`.

- **Found:** lsd reads `config.yaml`, `colors.yaml` and `icons.yaml` from
  `$XDG_CONFIG_HOME/lsd` or `~/.config/lsd`, on macOS too, any of the three
  alone (its README), and takes `--config-file <path>`; which release added
  the flag is not found. Its source says the search paths serve the config
  and the theme files alike, and does not show `colors.yaml` read beside a
  `--config-file` path, so the `xdg:` wire is the one sure to reach all three.
- **Done, unticked:** a `[cli.lsd]` plugin on `xdg:lsd`, its three files
  from `~/.config/lsd/`, `~/Library/Application Support/lsd/` or
  `$XDG_CONFIG_HOME/lsd/`, lsd's own order. lsd looks in `~/.config/lsd`
  before `$XDG_CONFIG_HOME/lsd` (`config_paths()`), so a target with an lsd
  config of its own keeps it over yours. `payload_home`'s
  `test_overlay_home_configs_of_lsd_htop_btop_and_less` passes, and `lean`
  keeps the four home; no target's lsd has listed on a carried config.
- **Ticks when:** lsd on a target lists with your config's colors and layout.

### 25. htop's and btop's configs ride (S)

htop and btop keep their layout in a config file, which stays home.

- **Found:** htop 3.5.3's man page: it reads `~/.config/htop/htoprc`, else
  `/etc/htoprc`; `$HTOPRC` names another; and it overwrites the file on a
  clean exit, so a target's htop writes into the session's tree and nothing
  comes home. btop 1.4.8 takes `-c, --config <file>` and `--themes-dir <dir>`
  (its `--help`); which release added them is not checked.
- **Done, unticked:** `[cli.htop]` on `env:HTOPRC`, and `[cli.btop]` on
  `xdg:btop` for `btop.conf` and `themes/`: btop takes its directory from
  `$XDG_CONFIG_HOME/btop` (`btop_config.cpp`), and `-c` with `--themes-dir`
  would be two flag wires, whose second alias replaces the first. The same
  `payload_home` case covers both, and passes; no target has opened either.
- **Ticks when:** both open on your layout on a target.

### 26. less's key bindings ride (S)

The `env` plugin carries `LESS`, but not a `lesskey` file.

- **Found:** less 710's man page: `$LESSKEYIN` names the source file, else
  `$XDG_CONFIG_HOME/lesskey`, `~/.config/lesskey` or `~/.lesskey`; less reads
  the source directly from version 582, and before it needed `lesskey` to
  compile a binary file. A target's older less ignores the source file, so
  the plugin helps from 582 on. Repology: RHEL 8 and its rebuilds ship 530,
  Debian 11 and Ubuntu 20.04 551, Amazon Linux 2 458, all older; Debian 12,
  Ubuntu 22.04 and 24.04 and RHEL 9 ship 590, Debian 13 668, Alpine,
  FreeBSD and Homebrew 710. macOS's own less is not listed there.
  `LESSKEY_CONTENT` takes the bindings inline.
- **Done, unticked:** `[cli.less]` on `env:LESSKEYIN`, from `$LESSKEYIN`,
  `$XDG_CONFIG_HOME/lesskey` or `~/.lesskey`, as written: its `#command` and
  `#env` lines are sections, which a comment strip would take. The same
  `payload_home` case covers it, and passes; no target's less has run a
  carried binding.
- **Ticks when:** a key bound in your lesskey works in a target's less.

### 27. psql's, sqlite's and tig's rc files ride (M)

`~/.psqlrc`, `~/.sqliterc` and `~/.tigrc` set up the tools people reach a
server's data and history with, and stay home. psql's and tig's can pull in
other files, so each needs an include-scan dialect of its own.

- **Found:** psql reads `~/.psqlrc` or `$PSQLRC`, preferring a version's
  `~/.psqlrc-19` or `~/.psqlrc-19.0`, after the system `psqlrc`, and `-X`
  skips both (its docs); its `\i` and `\ir` read another file and `\!` runs
  a shell command. sqlite3 3.55 reads `$XDG_CONFIG_HOME/sqlite3/sqliterc`,
  else `~/.config/sqlite3/sqliterc`, else `~/.sqliterc` (its man page), and
  `-init FILENAME` takes one more; older releases read `~/.sqliterc` alone,
  and its forum has floated deprecating that read. tig reads `$TIGRC_USER`, else
  `$XDG_CONFIG_HOME/tig/config`, `~/.config/tig/config` or `~/.tigrc`, and a
  `source` line includes another file (its tig(1) and tigrc(5)). A psqlrc's
  backslash commands and a tigrc's `source` reach other files, so neither is
  plain `conf`: each wants the include scan.
- **Do:** a plugin each: `env:PSQLRC`, `flag:sqlite3 -init`,
  `env:TIGRC_USER`, with a `pack.sh` dialect for psql's `\i` and `\ir` and
  tig's `source`.
- **Ticks when:** each tool on a target opens on your rc.

### 28. A fish user's own functions ride (M)

A fish user's aliases are functions under `~/.config/fish/functions/` and
lines in `conf.d/`; only an sh-style `~/.aliases` rides today. A functions
directory can hold a whole plugin manager's output, so it needs the include
scan and a size bound.

- **Found:** fisher lists its plugins in `$__fish_config_dir/fish_plugins`
  (its README) and each plugin's files in a universal variable
  `_fisher_<plugin>_files`, with the plugins in `_fisher_plugins`
  (`functions/fisher.fish`). Universal variables live in `fish_variables`,
  which `pack.sh` already reads for tide, so a fisher file can be told from
  one of yours by name. oh-my-fish keeps its packages under its own path and
  `$OMF_CONFIG` (`~/.config/omf`), and adds one snippet to `conf.d/`; fundle
  keeps plugins in `~/.config/fish/fundle` and puts their `functions/` on
  `fish_function_path` (each README), so neither writes into `functions/`.
- **Do:** the functions a user wrote (not a manager's) as a fish-dialect
  member, scanned as `config.fish` is.
- **Ticks when:** a function of your own runs in a target's fish, and a
  fisher-installed one stays home.

### 29. A target's packaged zsh plugins load (M)

zsh-autosuggestions and zsh-syntax-highlighting are distribution packages
(and Homebrew formulae) that a fresh account's rc may not load. Sourcing the
installed copy, as the framework loaders do, is not a plugin manager's
bootstrap: nothing is fetched.

- **Found:** each package installs `<name>.zsh` at
  `/usr/share/zsh/plugins/<name>/` on Arch (`pacman -Ql`) and Alpine
  (pkgs.alpinelinux.org), at `/usr/share/<name>/` on Debian
  (packages.debian.org) and Fedora (packages.fedoraproject.org), and at
  `$HOMEBREW_PREFIX/share/<name>/` under Homebrew (its caveats).
  zsh-syntax-highlighting has to be sourced last. Nix installs
  `share/zsh/plugins/<name>/` with a `share/<name>` link to it (nixpkgs'
  `package.nix`), so a profile's `~/.nix-profile/share/...` has both forms.
  openSUSE ships from the OBS project `shells:zsh-users`, whose spec's
  install path is not checked. Gentoo has no package in its main tree; the
  GURU and other overlays use `/usr/share/zsh/site-contrib/<name>/` or
  `/usr/share/zsh/site-functions/`.
- **Do:** source each from where its package installs it, when the target's
  rc has not.
- **Ticks when:** a target with both packaged and an empty `~/.zshrc` gets
  both in the session.

### 30. Weigh the configs that would stay home (S)

`~/.curlrc`, `~/.wgetrc`, `~/.netrc`, `~/.my.cnf`, `~/.npmrc`, kube's and gh's
configs hold credentials; `~/.ssh/config` is wrong on the far end;
`PYTHONSTARTUP` and `.gdbinit` run code the include scan cannot read. Each is
a request waiting to be written.

- **Found:** curl reads `$CURL_HOME/.curlrc`, `$XDG_CONFIG_HOME/curlrc`
  (from 7.73.0) or `~/.curlrc`, with no variable naming the file itself, and
  its lines are any option, `user` and `header` among them (curl 8.24's man
  page). wget reads `$WGETRC`, else `~/.wgetrc` (GNU's manual). npm requires
  `_auth`, `_authToken`, `username` and `_password` to be scoped to a
  registry (`//host/:_authToken`), so a dialect could drop those lines by
  name (npm's docs). gdb reads `$XDG_CONFIG_HOME/gdb/gdbinit`,
  `~/.config/gdb/gdbinit` or `~/.gdbinit`, plus a `./.gdbinit`, and runs any
  command in them (gdb's manual). `~/.netrc` is `machine`, `login` and
  `password` tokens, named by `$NETRC` or `--netrc-file` (everything.curl.dev):
  its purpose is the credential. `~/.my.cnf`'s `[client]` group holds
  `password=`, and `!include` and `!includedir` pull in other files (MySQL's
  manual). kubectl merges the files `$KUBECONFIG` lists, else
  `~/.kube/config`, which hold tokens, client certificates and `exec`
  plugins (kubernetes.io). gh keeps its files in `$GH_CONFIG_DIR`, else
  `$XDG_CONFIG_HOME/gh` (gh's manual). ssh_config's `IdentityFile` and
  `Include` name local paths, and `ProxyCommand` and `LocalCommand` run
  commands (ssh_config(5)).
- **Decided:** `~/.curlrc`, `~/.wgetrc`, `~/.my.cnf` and `~/.npmrc` ride as
  plugins with `default = "off"`, each through a dialect that drops its
  credential lines: curl's `user`, `proxy-user`, `header`, `oauth2-bearer`,
  `cert`, `key` and `pass` and their short forms; wget's `user`, `password`,
  the `http_`, `ftp_` and `proxy_` pairs and `header`; mysql's `password` and
  `!include` lines; npm's `//`-scoped lines and a bare `_auth`. `~/.netrc`,
  kubeconfig, gh's config, `~/.ssh/config`, `PYTHONSTARTUP` and `.gdbinit`
  stay home.
- **Do:** the four plugins and their dialects; the six that stay home go
  under [SUPPORT.md's _Already turned down_](SUPPORT.md#already-turned-down)
  with their reasons.
- **Ticks when:** each has a plugin or a turned-down entry.

### 33. A plugin says the tool version its files need (M)

A carried config the target's tool is too old to read is ignored without a
word: eza's `theme.yml` before 0.19.2 (Ubuntu 24.04), lsd's `colors.yaml`
before 1.0.0 (Debian 12), and the fzf and less cases 31 and 32 work around.

- **Done, unticked:** a plugin's `needs = "<version>"` is a row of
  `$_HI_PLUGIN_NEEDS` (`scripts/pack_plugins.sh`), turned down where it is no
  version or the plugin has no tool; the eza plugin needs 0.19.2 and lsd's
  1.0.0. `hi --doctor <target>` asks the first of each riding plugin's
  commands the target has for its `--version`, in one more call, and warns
  below the version, naming the file that rides (`scripts/doctor_target.sh`).
  `payload_overlay`'s `test_plugin_needs_is_a_version_of_its_tool` and
  `doctor_target`'s `test_target_holds_a_tool_to_its_plugins_needs` pass,
  the latter over a stub eza 0.18.2 and six pairs of the version compare; no
  real target has run it. A session says so too as it starts: the needs of
  each plugin whose file rode are a row of `wiring.sh`'s `_HI_NEEDS`, and
  `load.sh`'s `_hi_needs_say` asks the tool its version, a fork a row, and
  names an older one with the file, after the header. `payload_overlay`'s
  `test_plugin_needs_rides_as_a_wiring_row` and `load`'s
  `test_session_names_a_tool_older_than_its_files_need` hold the two halves;
  neither has run.
- **Ticks when:** a target whose eza is older than a plugin's `needs` says so
  in `hi --doctor` and as a session starts, and the suites cover the version
  compare.

### 34. A target suite runs on the oldest releases in support (M)

The target suites run on Debian and Alpine images; none on RHEL 8, whose zsh
5.5.1 is hi's floor and whose tmux is 2.7, nor on Ubuntu 22.04 or openSUSE
Leap 16.0.

- **Found:** Docker Hub's `opensuse/leap` has `16.0` and `16.1` tags, and
  `rockylinux/rockylinux` a plain `8` tag (its tags API). `dl.rockylinux.org/pub/rocky/8/BaseOS/x86_64/os/` and
  `cdn.opensuse.org/distribution/leap/16.0/repo/oss/x86_64/` answer; which
  packages the Leap repository holds was not read, its listing being too long
  to fetch.
- **Done, unticked:** the `ssh_oldest` suite (`tests/targets/`, in the e2e
  group) builds `sshd-rocky8`, `sshd-ubuntu2204` and `sshd-leap160`, each
  pinned by digest, and runs a command under every login shell the image has
  and an interactive session under each shell hi styles there, with the tree
  gone afterwards and every transcript free of shell errors. `ci.yml`'s e2e
  shards allow the Rocky and openSUSE package hosts. On a developer's docker
  the three images build and every case passes. Rocky 8's sshd refuses a
  client whose config offers only sntrup761 and mlkem768, which OpenSSH 8.0
  has neither of, so the suite's ssh offers curve25519 as well; an sshd that
  never answers prints one more ssh try and the container's log
  (`tests/lib/ssh.sh`'s `_hi_sshd_container`).
  No CI run has built the images, so the openSUSE hosts in the allowlist are
  unread guesses, and the suite's two shard costs are estimates. Left
  for the tick: `rockylinux/rockylinux` and `opensuse/leap` as floors of
  `check_tool_versions.local.sh`, once `dependabot.yml` ignores them, and the
  suite in [COMPATIBILITY.md](COMPATIBILITY.md#the-targets-os)'s glibc row.
  A kept session on Rocky 8's tmux 2.7 is not in it.
- **Ticks when:** CI's target suites pass on all three.

### 38. A script regenerates the compatibility matrix (S)

[COMPAT-MATRIX-V1.md](COMPAT-MATRIX-V1.md) took some forty page reads by hand;
Repology's API answers the same per project, from a shell that reaches it.

- **Do:** a script under `tests/scratch/` that reads Repology's API and
  Apple's plists for the matrix's tools and releases, and prints the tables,
  run from the maintainer's shell.
- **Ticks when:** it writes the next version's tables.

### 39. A kept zellij session times out when `list-clients` answers empty (S)

Third-party reports say zellij 0.44's `action list-clients` can print nothing
for a session with no client. `common/keep.sh`'s `_hi_keep_attached` reads
any answer but a lone `CLIENT_ID` header as attached, so such a session never
times out.

- **Do:** check the report on a zellij 0.44 target, and if it holds, read an
  empty answer as detached.
- **Ticks when:** a kept zellij 0.44 session with no client times out, and a
  `keep` case covers the empty answer.

### 42. The test images build from a layer cache (M)

Every e2e shard and every coverage shard that runs an ssh suite builds its
images from nothing: an apt, dnf, apk or zypper install and, for the
framework images, a pinned installer's download each. `hi-test-sshd` alone is
kept between runs, as a saved image
([TESTING.md](TESTING.md#the-images-are-files-the-build-contexts-are-not)).
A BuildKit layer cache on GitHub's cache backend would keep every image's
layers until its Dockerfile or its base digest moves.

- **Found:** each build prints its seconds (`_hi_build_image`); no CI run has
  been read for them, so the builds' share of a shard is not known. Which
  buildx driver a cache export needs is not checked against Docker's docs.
- **To decide:** whether the seconds are worth it. A layer cache freezes an
  image's packages when it is written, where every run now installs current
  ones, and it puts a builder's setup in each job.
- **Do, if yes:** `_hi_build_image` takes build arguments from the
  environment, and the e2e and coverage shards set the builder and the cache
  flags.
- **Ticks when:** decided, and where the answer is yes, a shard's second run
  builds its images from the cache.

### 43. The kind node image and the nix store come from a cache (S)

`e2e-backends`' kube shard pulls kind's node image and `packaging-smoke`
fetches the flake's closure from `cache.nixos.org` on every run.

- **Found:** neither is measured, in seconds or in size. Each is expected to
  be large against the repository's cache limit, which is not checked.
- **To decide:** whether either is worth its share of that limit, from one
  run's step times and the two sizes.
- **Ticks when:** decided, and where the answer is yes, a second run of the
  job reads from the cache.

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
