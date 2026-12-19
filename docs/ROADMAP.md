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
- **Not done or not run:** 14 waits on a real login; 16 on an Apple silicon
  Mac target; 18 to 30 are not started; 2 on the 1.0.0 tag; 4 to 6 on an
  upstream account or review. Not recorded as run: the ci group over the
  stall guard's KILL fix and the drop of a held tree with no watcher
  (`common/core.sh`, `load.sh`). Not run here: the e2e and backends groups
  over the shfmt 3.15.0 reformat, `_hi_signal`, `scripts/rc.sh`'s
  `_hi_rc_parts` and `load.sh`'s `_hi_path_extend`; the `podman`, `nerdctl`
  and `nomad` suites, over a session's login zsh included; a connect on from a session to a second target. Run only by CI's
  jobs on their platforms: the BSD line of `.github/scripts/bsd_loopback.sh`,
  and `_hi_signal`'s `ps` reads (macOS, the BSDs) and Git Bash `/proc` read.
  Run only by a tape render: the fixtures' nomad stop. Not measured on a Mac:
  that a login zsh there puts Homebrew's nano first, and `nano` and `$EDITOR`
  through `common/nano.sh` in a real session.
- **Open questions:** when the 1.0.0 tag is cut, and whether 2 lands before
  it.

## Order of work

- 16, once a Mac target shows it.
- 18, 19, 22, 20 and 21.
- 14, once a real login shows it.
- 23 to 27, then 30, 28 and 29.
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

### 18. The ip cell hides the common virtual bridges (S)

`_HI_IP_HIDE`'s default hides docker's, podman's, libvirt's, LXD's and incus's
bridges, but not VirtualBox's `vboxnet*`, VMware's `vmnet*`, classic LXC's
`lxcbr*`, multipass's `mpqemubr*`, waydroid's, a kubernetes node's (`cni0`,
`flannel*`, `cali*`, `cilium*`, `kube-ipvs*`), or macOS's VM bridges
(`bridge1*`, `vmenet*`: UTM, Lima, Colima, Parallels). A Mac running a VM or a
k3s node shows those addresses.

- **Do:** add the globs to the default; `scripts/settings`' row writes the
  docs.
- **Ticks when:** the header suite's ip cases hide an address on each new
  glob's interface.

### 19. The sudo alias covers doas (S)

`_HI_SUDO_ALIAS` aliases `sudo` alone (`common/aliases.sh`,
`common/config.fish`). Where `doas` stands in for it (Alpine, OpenBSD, a
minimal Arch or Void), `doas vim` loses the vim alias's flags.

- **Do:** the same alias, and fish's function, for `doas` where it is
  installed.
- **Ticks when:** `doas vim` under `_HI_SUDO_ALIAS=1` runs the aliased vim in
  bash, zsh and fish.

### 20. The ip cell finds an ip outside the PATH (S)

`ip` lives in `/sbin` or `/usr/sbin` on openSUSE, older RHEL and others, which
a login that is not root may not have on `$PATH`. The cell then falls back to
`hostname -I`, which busybox and some builds lack, and shows `IP: ?`. Which
distributions this reaches is not checked.

- **Do:** try `/usr/sbin/ip` and `/sbin/ip` by path when `ip` is not on
  `$PATH`.
- **Ticks when:** a target whose `ip` is only in `/sbin` shows its address.

### 21. ls colors where only -G does (S)

`_HI_LS_OPTS` tries `--color=auto` alone (`common/aliases.sh`). FreeBSD's `ls`,
and macOS's before about 13 (not checked), color with `-G`; GNU's `-G` is "no
group", so it can be tried only after `--color` fails and only on Darwin or
FreeBSD.

- **Do:** fall back to `-G` there.
- **Ticks when:** the `ls` alias colors on FreeBSD and leaves GNU's alone.

### 22. Package rows that warn on a stock system are plain rows (S)

`"+gpg"` (useful) warns on every stock Mac, and `"+ping"` and `"+hostname"`
(base) are missing from most container images and from a minimal Fedora or
Arch. Both groups are off by default, so this reaches whoever turns them on.

- **Do:** make the three ordinary rows, shown installed or missing.
- **Ticks when:** a stock Mac and a `fedora` container raise no alarm under
  `useful base`.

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

### 23. Helix's themes and micro's colorschemes ride (S)

A theme of your own is a file under `helix/themes/` or `micro/colorschemes/`,
which stay home while the configs that name them ride; kak's colors and
zellij's themes already ride as a directory.

- **Do:** a directory member for each in `config/plugins`.
- **Ticks when:** a target's helix and micro open on a theme of your own.

### 24. lsd's config rides (S)

The package check takes lsd as eza's alternative, but no plugin carries its
`config.yaml` and `colors.yaml`. Whether lsd takes a config path by flag is not
checked; the `xdg:` wire is the fallback.

- **Do:** a `[cli.lsd]` plugin.
- **Ticks when:** lsd on a target lists with your config's colors and layout.

### 25. htop's and btop's configs ride (S)

htop reads `$HTOPRC` and writes its config back on exit, into the session's
tree; btop's `btop.conf` has no variable known here. Neither is checked
against the tool.

- **Do:** a plugin each, btop's on the `xdg:` wire if it has no flag.
- **Ticks when:** both open on your layout on a target.

### 26. less's key bindings ride (S)

The `env` plugin carries `LESS`, but not a `lesskey` file, which less reads
through `LESSKEYIN` (from less 582, not checked).

- **Do:** a plugin for the `lesskey` source file.
- **Ticks when:** a key bound in your lesskey works in a target's less.

### 27. psql's, sqlite's and tig's rc files ride (S)

`~/.psqlrc` (`$PSQLRC`), `~/.sqliterc` (`sqlite3 -init`) and `~/.tigrc`
(`$TIGRC_USER`) are plain config files, for the tools people reach a server's
data and history with.

- **Do:** a plugin each, `conf` dialect.
- **Ticks when:** each tool on a target opens on your rc.

### 28. A fish user's own functions ride (M)

A fish user's aliases are functions under `~/.config/fish/functions/` and
lines in `conf.d/`; only an sh-style `~/.aliases` rides today. A functions
directory can hold a whole plugin manager's output, so it needs the include
scan and a size bound.

- **Do:** the functions a user wrote (not a manager's) as a fish-dialect
  member, scanned as `config.fish` is.
- **Ticks when:** a function of your own runs in a target's fish, and a
  fisher-installed one stays home.

### 29. A target's packaged zsh plugins load (M)

zsh-autosuggestions and zsh-syntax-highlighting are distribution packages
(and Homebrew formulae) that a fresh account's rc may not load. Sourcing the
installed copy, as the framework loaders do, is not a plugin manager's
bootstrap: nothing is fetched. The paths per distribution are not checked.

- **Do:** source each from where its package installs it, when the target's
  rc has not.
- **Ticks when:** a target with both packaged and an empty `~/.zshrc` gets
  both in the session.

### 30. Weigh the configs that would stay home (S)

`~/.curlrc`, `~/.wgetrc`, `~/.netrc`, `~/.my.cnf`, `~/.npmrc`, kube's and gh's
configs hold credentials; `~/.ssh/config` is wrong on the far end;
`PYTHONSTARTUP` and `.gdbinit` run code the include scan cannot read. Each is
a request waiting to be written.

- **Do:** decide each, with what would make carrying it safe (a dialect that
  drops the credential lines, as git's does); what stays home goes under
  [SUPPORT.md's _Already turned down_](SUPPORT.md#already-turned-down) with
  its reason.
- **Ticks when:** each has a plugin or a turned-down entry.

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
