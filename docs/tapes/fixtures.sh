#!/usr/bin/env bash
# Demo-tape fixtures: the targets docs/tapes/*.tape connect to, shaped like
# the e2e fixtures (tests/test_lib.sh) but standalone - a tape render happens
# outside the test harness, on a machine that just has the backends installed.
# Everything lands under /tmp/hi-demo so `down` can remove it wholesale, and
# every container carries `--label hi.demo=1` so a crashed render can't leak
# one: `down` sweeps the label rather than a list of names it has to be kept in
# step with. The label and not a `hi-demo-*` name prefix, because **a target is
# named for its own hostname** - the tape types `hi db-prod` and the prompt that
# comes back says `db-prod`, which a prefix would break. Nomad is the exception
# and cannot help it: an alloc is addressed by ID, so `hi <alloc-id>` lands on
# `batch-7` and no naming can make those match.
#
# Not sourced by anything; invoked from the tapes' Hide blocks:
#
#   docs/tapes/fixtures.sh up demo|packages|editors|overlay|colors|keep|complete|run
#   docs/tapes/fixtures.sh drop <name>
#   docs/tapes/fixtures.sh down
set -euo pipefail

_HI_DEMO_DIR=/tmp/hi-demo
_HI_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# the account on the sshd boxes; up_ssh sets it to the persona's
_HI_DEMO_SSH_USER=hitest

# the sshd entrypoint's common tail - shared with tests/lib/ssh.sh's
# _hi_sshd_entrypoint so a demo box and an e2e one are locked down the same
# way, rather than this file drifting its own copy the way it once had
# shellcheck source=../../tests/dockerfiles/sshd-entrypoint.sh
source "$_HI_ROOT/tests/dockerfiles/sshd-entrypoint.sh"

# demo_wait_for <what> <cmd...> - poll <cmd> once a second for 30s. Returns 0
# the first time it succeeds; otherwise names <what> on stderr and returns 1,
# so a fixture that never came up says which one rather than failing the tape
# further down with something unrelated.
# demo_step <what> - a timestamped line on stderr, which the tapes send to
# /tmp/hi-demo.log. generate.sh prints that log's tail when a tape times out
# waiting for fixture-ok, so a stalled step names itself: every step here was
# silent, and a CI render that hung left an empty log and no clue.
function demo_step() {
  printf '[%s] fixtures: %s\n' "$(date -u +%H:%M:%S)" "$*" >&2
}

function demo_wait_for() {
  local what="$1" i=0
  shift
  while ((i < 30)); do
    "$@" >/dev/null 2>&1 && return 0
    sleep 1
    i=$((i + 1))
  done
  echo "$what never answered" >&2
  return 1
}

# a throwaway keypair and an ssh config the ssh tape's `hi -F` points at, so
# the demo never touches the renderer's ~/.ssh
function demo_keypair() {
  [ -f "$_HI_DEMO_DIR/key" ] || ssh-keygen -q -t ed25519 -N "" -f "$_HI_DEMO_DIR/key"
}

function demo_sshd_image() {
  # Two images: the e2e sshd base from tests/dockerfiles/sshd-debian.Dockerfile
  # (its context is the entrypoint below, alone in its own directory so the
  # checkout is not sent to the daemon twice), and the demo target from
  # tests/dockerfiles/demo-sshd.Dockerfile on top of it - the clean checkout
  # further down is that one's context. No hi configuration lives on the box:
  # a session ignores a say-hi the target has and runs on the overlay it ships,
  # so each demo's settings go in the client's overlay like any other's.
  #
  # The account is the persona's, not the e2e suites' hitest: the Dockerfile
  # renames it, and the entrypoint seeds the key for the name it was renamed to.
  mkdir -p "$_HI_DEMO_DIR/base"
  {
    printf '#!/bin/bash\nset -e\n'
    printf '%s\n' "${_HI_SSHD_ENTRYPOINT_BODY//hitest/$_HI_DEMO_SSH_USER}"
  } >"$_HI_DEMO_DIR/base/entrypoint.sh"
  chmod +x "$_HI_DEMO_DIR/base/entrypoint.sh"
  demo_step "building the sshd base image (a cold runner fetches its packages here)"
  docker build --progress=plain -t hi-demo-sshd-base \
    -f "$_HI_ROOT/tests/dockerfiles/sshd-debian.Dockerfile" "$_HI_DEMO_DIR/base" >&2
  # A clean copy rather than the live checkout as context: .git and dist/ would
  # bloat the build context and the image alike.
  #
  # From HEAD by default, because a demo should show a state that exists in the
  # history. $HI_DEMO_SOURCE=worktree renders what is in front of you instead -
  # which matters more than it sounds: the *client* side of every tape is the
  # working tree either way, so rendering a dirty tree without this gives you a
  # new client talking to an old target, and the GIF quietly lies.
  rm -rf "$_HI_DEMO_DIR/checkout"
  mkdir -p "$_HI_DEMO_DIR/checkout"
  if [ "${HI_DEMO_SOURCE:-head}" = worktree ]; then
    # tracked files only, uncommitted contents included - the same set
    # `git archive` would take, read from the working tree
    (cd "$_HI_ROOT" && git ls-files -z | tar --null -T - -cf -) |
      tar -x -C "$_HI_DEMO_DIR/checkout"
  else
    (cd "$_HI_ROOT" && git archive HEAD | tar -x -C "$_HI_DEMO_DIR/checkout")
  fi
  demo_step "building the demo sshd image from the ${HI_DEMO_SOURCE:-head} tree"
  docker build --progress=plain -t hi-demo-sshd --build-arg BASE=hi-demo-sshd-base \
    --build-arg "LOGIN=$_HI_DEMO_SSH_USER" \
    -f "$_HI_ROOT/tests/dockerfiles/demo-sshd.Dockerfile" "$_HI_DEMO_DIR" >&2
  demo_step "images built"
}

# demo_ssh_block <name> - the Host block that reaches the running sshd
# container <name>: its published port, the demo key, and no known_hosts. The
# one place the shape is spelled, for both files it lands in (the -F config
# below, and the throwaway ~/.ssh/config the colors and run demos read).
function demo_ssh_block() {
  local port
  port="$(docker port "$1" 22/tcp | head -1)"
  port="${port##*:}"
  cat <<EOF
Host $1
  HostName 127.0.0.1
  Port $port
  User $_HI_DEMO_SSH_USER
  IdentityFile $_HI_DEMO_DIR/key
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
  LogLevel ERROR
EOF
}

function up_ssh() { # <login> <name...> - one sshd box per name, off the one image
  local name
  _HI_DEMO_SSH_USER="$1"
  shift
  demo_keypair
  demo_sshd_image
  : >"$_HI_DEMO_DIR/ssh_config"
  for name in "$@"; do
    docker rm -f "$name" >/dev/null 2>&1 || true
    # --hostname as well as --name: docker's own default hostname is a random
    # 12-char hex ID, which makes for an ugly, meaningless color in the
    # header's user@host line. The two match so the ssh_config Host, the name
    # the tape types, and the prompt that answers are all one word.
    docker run -d --rm --name "$name" --hostname "$name" --label hi.demo=1 \
      -p 127.0.0.1::22 \
      -e PUBKEY="$(cat "$_HI_DEMO_DIR/key.pub")" hi-demo-sshd >/dev/null
    demo_ssh_block "$name" >>"$_HI_DEMO_DIR/ssh_config"
  done
  # wait for every sshd to answer before the tape types anything
  demo_step "waiting for sshd on: $*"
  for name in "$@"; do
    demo_wait_for "sshd for $name" \
      ssh -F "$_HI_DEMO_DIR/ssh_config" "$name" true
  done
}

# a bare shell-only image per flavor, the docker/podman e2e shape. <name> is
# both the container's name and its hostname: the tape types the first and the
# prompt shows the second, and a demo where those differ reads as a bug in hi.
# It also gives the header's color-hash line something meaningful to hash
# instead of the backend's random container ID.
#
# <login> is the account the session lands in, layered over the flavor's image
# by tests/dockerfiles/demo-login.Dockerfile; without one it is the image's
# own, root. <ps1> is the prompt that account's rc leaves where the distro's
# differs from the image's - what shows on a box whose session has hi's
# prompt off.
function up_container() { # <backend> <name> <flavor: debian|tools|web|zsh|fish|fish-bash> [login] [ps1]
  demo_step "starting $2 on $1 ($3${4:+, as $4})"
  local backend="$1" name="$2" flavor="$3" login="${4:-}" ps1="${5:-}" image
  # rootless podman's build network (slirp4netns) sends DNS straight to the
  # host's upstream resolver, past the one a CI egress filter answers - so
  # apk/apt inside the build cannot resolve. The host's network is the host's
  # resolver; docker's builds already go through it.
  local -a net=() run=(tail -f /dev/null) runopt=()
  [ "$backend" != podman ] || net=(--network=host)
  # the tapes run sudo in these boxes, which refuses under no-new-privileges,
  # and a docker daemon may default to it
  [ "$backend" != docker ] || runopt=(--security-opt no-new-privileges=false)
  case "$flavor" in
  debian) image=debian:bookworm-slim ;;
  # the debian with your tools on it - git, nano, vim, bat, and a checkout under
  # /root/app - which is what the feature tapes have to show; the Dockerfile
  # says what each is for
  tools)
    "$backend" build "${net[@]}" -t hi-demo-tools-img \
      -f "$_HI_ROOT/tests/dockerfiles/demo-debian.Dockerfile" "$_HI_DEMO_DIR" >&2
    image=hi-demo-tools-img
    ;;
  # the web host: systemd as init and nginx under it (the Dockerfile says
  # why), so PID 1 is systemd, run as root whatever account the login image
  # sets, with the cgroup and the tmpfs mounts it needs inside a container
  web)
    "$backend" build "${net[@]}" -t hi-demo-web-img \
      -f "$_HI_ROOT/tests/dockerfiles/demo-web.Dockerfile" "$_HI_DEMO_DIR" >&2
    image=hi-demo-web-img run=(/sbin/init)
    runopt+=(--privileged --cgroupns=host -v /sys/fs/cgroup:/sys/fs/cgroup:rw --tmpfs /run --tmpfs /run/lock -u root)
    ;;
  # fish-bash is fish with bash beside it: a box hi can give a *full* session on, in fish
  # (fish leads the shell tree) - the overlay demo's second target, since
  # the bash-less aliases-only tier is not that demo's subject
  zsh | fish | fish-bash)
    "$backend" build "${net[@]}" -t "hi-demo-$flavor-img" --build-arg "PKGS=${flavor/-/ } git" \
      -f "$_HI_ROOT/tests/dockerfiles/alpine-shell.Dockerfile" "$_HI_DEMO_DIR" >&2
    image="hi-demo-$flavor-img"
    ;;
  *)
    echo "unknown flavor: $flavor" >&2
    return 1
    ;;
  esac
  if [ -n "$login" ]; then
    "$backend" build "${net[@]}" -t "hi-demo-$flavor-$login" --build-arg "BASE=$image" \
      --build-arg "LOGIN=$login" --build-arg "PS1_STOCK=$ps1" \
      -f "$_HI_ROOT/tests/dockerfiles/demo-login.Dockerfile" "$_HI_DEMO_DIR" >&2
    image="hi-demo-$flavor-$login"
  fi
  "$backend" rm -f "$name" >/dev/null 2>&1 || true
  "$backend" run -d --rm --name "$name" --hostname "$name" --label hi.demo=1 \
    ${runopt[@]+"${runopt[@]}"} "$image" "${run[@]}" >/dev/null || return 1
  [ "$flavor" = web ] || return 0
  # nginx up under systemd before the tape types: a box still booting would
  # answer the first request with nothing at all
  local _
  for _ in $(seq 120); do
    [ "$("$backend" exec "$name" systemctl is-active nginx 2>/dev/null)" != active ] || return 0
    sleep 0.5
  done
  echo "$name: nginx never came up under systemd" >&2
  "$backend" exec "$name" systemctl --failed --no-pager >&2 || true
  return 1
}

# one poll of the hi-demo allocation: stash the running alloc's short ID and
# say whether there was one.
function demo_alloc_running() {
  nomad job allocs -t '{{ range . }}{{ if eq .ClientStatus "running" }}{{ .ID }}{{ end }}{{ end }}' hi-demo \
    2>/dev/null | cut -c1-8 >"$_HI_DEMO_DIR/alloc"
  [ -s "$_HI_DEMO_DIR/alloc" ]
}

function up_nomad() {
  command -v nomad >/dev/null || {
    echo "nomad is not installed" >&2
    return 1
  }
  pkill -f 'nomad agent -dev' 2>/dev/null || true
  nomad agent -dev >"$_HI_DEMO_DIR/nomad.log" 2>&1 &
  echo $! >"$_HI_DEMO_DIR/nomad.pid"
  # not fatal: the job run below is the real gate, and it reports its own
  # failure. A timeout here just says so rather than passing silently.
  demo_wait_for 'the nomad agent' nomad status || true
  cat >"$_HI_DEMO_DIR/demo.nomad.hcl" <<'EOF'
job "hi-demo" {
  type = "service"
  group "g" {
    task "box" {
      driver = "docker"
      config {
        image    = "debian:bookworm-slim"
        hostname = "batch-7"
        command  = "tail"
        args     = ["-f", "/dev/null"]
      }
    }
  }
}
EOF
  nomad job run "$_HI_DEMO_DIR/demo.nomad.hcl" >/dev/null
  demo_wait_for 'the hi-demo allocation' demo_alloc_running
}

function up_kube() {
  command -v kind >/dev/null || {
    echo "kind is not installed" >&2
    return 1
  }
  kind get clusters 2>/dev/null | grep -x hi-demo >/dev/null ||
    kind create cluster --name hi-demo --wait 120s >/dev/null 2>&1
  # a pod's hostname *is* its name, so naming it for the host is all it takes
  # for `hi api-7` to answer as api-7. The cluster keeps the hi-demo name: it
  # is never on screen, and `kind delete cluster` is what tears it down.
  kubectl --context kind-hi-demo delete pod api-7 --ignore-not-found >/dev/null 2>&1
  kubectl --context kind-hi-demo run api-7 --image=alpine:3.24 \
    --restart=Never --command -- sleep infinity >/dev/null
  kubectl --context kind-hi-demo wait --for=condition=Ready pod/api-7 --timeout=120s >/dev/null
}

# The *client* side of every tape: an rc the tape sources so the outside shell
# is the persona's machine rather than the renderer's. It starts from the
# prompt that machine's stock rc leaves (demo_stock_ps1) and sources hi's rc
# over it, so what draws is what hi decides from the demo's settings.sh: the
# stock prompt where hi is off at home, hi's own where it is on. vhs's own
# prompt is not one hi knows as stock, so left in place hi would stand down
# for it as for a prompt of the user's.
#
# The identity needs both halves. $_HI_WHOAMI_CACHE/$_HI_HOSTNAME_CACHE are what
# hi resolves *colors* from, so priming them makes the prompt's colors the ones
# that user@host really would get. The rendered text needs a different lever per
# shell: bash expands \u and \h itself, zsh's %n reads $USERNAME (which zsh will
# not let a script reassign), and fish reads $USER and prompt_hostname. So bash
# and zsh get the two escapes substituted back out of the finished prompt, and
# fish gets the variable and the function. Everything else on the line stays
# the real prompt - its colors, its separator, its git segment.
#
# Written through sed rather than an unquoted heredoc so the rc's own ${...}
# survives being generated.
# The per-demo configuration, written as the overlay's settings.sh rather than
# exported into the client shell. That is not a style choice - it is the only
# lever that reaches both ends: _hi_session_env (hi.sh) forwards the target
# color and the tags and nothing else, so a _HI_DISABLE_* or
# _HI_HEADER_* exported here would style the client and leave the session it
# opens on stock defaults. settings.sh is _HI_OVERLAY_FILES[0], so hi ships it
# to the target and both sides read the same file.
#
# Written to $_HI_SETTINGS's own contract (scripts/install.sh): a `#!/bin/sh`
# line and `export NAME='value'` lines, nothing else - fish sources this file
# too, and doctor.sh fails a settings.sh that only parses as sh.
#
# Body on stdin, into the client's overlay dir; the only writer of the format.
# demo.tape's is the one opt-in and nothing else: the stock defaults on
# purpose, as the one shot that shows everything on.
function demo_settings() { # body on stdin
  local out="$_HI_DEMO_DIR/config/settings.sh"
  mkdir -p "$(dirname "$out")"
  {
    printf '#!/bin/sh\n'
    printf '# written by docs/tapes/fixtures.sh for this demo only\n'
    cat
  } >"$out"
}

# The demo ssh roster, written outside the overlay because neither thing that
# reads it looks there: it is the file $_HI_SSH_CONFIG has to end up pointing
# at. Getting this in front of the two demos that show ssh hosts is not
# neatness - reading the renderer's real ~/.ssh/config would put their hostnames
# into a committed GIF.
#
# Shared by colors and complete, so the two GIFs name the same boxes - the color
# demo resolves them, the completion demo lists what carries them - but they
# reach the file by different routes, and the difference is forced:
#
#   colors    exports a throwaway $HOME, which paths.sh:80 derives
#             $_HI_SSH_CONFIG from. It reads files and starts nothing, so a
#             fake $HOME costs it nothing.
#   complete  sets $_HI_SSH_CONFIG directly, *after* the rc. It cannot fake
#             $HOME: podman keeps its storage there and kubectl its
#             ~/.kube/config, so a throwaway one empties two of the four
#             backends the demo exists to show.
#
# The same roster with real connection details for the sshd boxes named, for
# the demos that both *list* hosts and *connect* to one from a throwaway $HOME:
# the tape types `hi db-prod` bare, so its port and key have to be in the file
# ssh reads. `# Tags:` goes above each live block given a tag - it is what the
# hosttag pins resolve from; colors leaves db-prod's off for its tape's
# `hi --add-tag` to write.
function demo_ssh_config_live() { # <name:tag...>; none: db-prod is a plain roster row
  local spec name tag plain="web-prod"
  [ $# -gt 0 ] || plain="db-prod web-prod"
  mkdir -p "$_HI_DEMO_DIR/home/.ssh"
  {
    for spec in "$@"; do
      name="${spec%%:*}"
      tag="${spec#*:}"
      [ -n "$tag" ] && printf '# Tags: %s\n' "$tag"
      demo_ssh_block "$name"
      echo
    done
    cat <<EOF
# Tags: prod
Host $plain
  User deploy

# Tags: staging
Host db-staging
  User deploy

# Tags: desktop
Host workshop
  User admin

Host build-box
  User ci

Host bastion
  User root
EOF
  } >"$_HI_DEMO_DIR/home/.ssh/config"
}

# ...and the colors overlay, which lands somewhere else again: paths.sh:46
# reads `colors` out of $_HI_CONFIG_DIR, the same overlay dir every other demo
# writes its settings.sh into. Two live sshd boxes, one per pinned tag, so the
# preview's table and the two sessions after it are the same names.
function up_colors() {
  up_ssh kai db-prod dev-1 || return 1
  demo_ssh_config_live db-prod: dev-1:dev
  demo_overlay colors <<'EOF'
# pins beat the name hash; everything unpinned still resolves on its own
[username]
root      = "red"

[hostname]
bastion   = "yellow"

[hosttag]
prod      = "red"
dev       = "green"
staging   = "yellow"
desktop   = "green"

# atom's one dark, for every name
[scheme]
colors    = "e06c75 98c379 e5c07b 61afef c678dd 56b6c2 ef596f 89ca78 e5c07b 61afef d55fde 2bbac5 d19a66 f0a1b0 3fb3a8 b5e07a a06ad6 e88a78 d8b567 7ec8f0 7c8ff0 8ee3c7 f0b088 c8a2f0"
EOF
}

# The other overlay files a demo can ship, into the same $_HI_DEMO_DIR/config
# that settings.sh lands in - hi.sh's _HI_OVERLAY_FILES carries both to the
# target, which is the point of showing either. Body on stdin. <name> may
# carry a subdirectory (micro/settings.json, say) - mkdir -p covers both.
function demo_overlay() { # <name> - body on stdin
  mkdir -p "$_HI_DEMO_DIR/config/$(dirname "$1")"
  cat >"$_HI_DEMO_DIR/config/$1"
}

# demo_stock_ps1 <shell> <os> - the prompt <os>'s stock rc leaves in <shell>,
# as _hi_ps1_stock lists it (common/bash.sh, common/zsh.zsh): one hi takes
# over at home when its prompt is on. fish has no string to seed; its rc puts
# fish's own fish_prompt back.
function demo_stock_ps1() {
  # `/` between the two: `bash:<word>` reads as an image tag to drift's pin check
  case "$1/$2" in
  bash/ubuntu) printf '%s' '\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ ' ;;
  bash/arch) printf '%s' '[\u@\h \W]\$ ' ;;
  zsh/macos) printf '%s' '%n@%m %1~ %# ' ;;
  zsh/fedora) printf '%s' '[%n@%m]%~%# ' ;;
  fish/*) ;;
  *)
    echo "no stock prompt for $1 on ${2:-an unnamed os}" >&2
    return 1
    ;;
  esac
}

# The rc template's substitutions, in one place rather than once per shell: the
# three rc *bodies* below differ for real, the sed line never did. Reads
# client_rc's locals, so it lives with it and nowhere else. The stock prompt
# goes ahead of the body by printf: its backslashes are sed's own escapes.
function rc_sed() { # <outfile> - body on stdin
  {
    [ -z "$ps1" ] || printf "PS1='%s'\n" "$ps1"
    sed -e "s/@USER@/$user/g" -e "s/@HOST@/$host/g" \
      -e "s#@HOME@#$home#g" -e "s#@ROOT@#$_HI_ROOT#g" \
      -e "s#@CONFIG@#$_HI_DEMO_DIR/config#g"
  } >"$1"
}

function client_rc() { # <shell> <user> <hostname> [os]
  local shell="$1" user="$2" host="$3" home ps1
  ps1="$(demo_stock_ps1 "$shell" "${4:-}")" || return 1
  home="$(dirname "$_HI_ROOT")"
  # Every up:* calls this before writing its overlay, so this is the one place
  # that can guarantee a demo gets its own configuration and no one else's.
  # Without it a render of demo.tape straight after packages.tape would inherit
  # docker's overlay from /tmp and quietly stop being the defaults shot. The
  # whole directory, not just settings.sh: `colors` is an overlay file too and
  # would leak the same way.
  rm -rf "$_HI_DEMO_DIR/config"
  mkdir -p "$_HI_DEMO_DIR/config"
  # the throwaway $HOME every tape stands in - the client prompt then reads ~
  # rather than the renderer's checkout path, and carries none of its git
  # markers - whether or not its fixture puts anything there
  mkdir -p "$_HI_DEMO_DIR/home"
  # $_HI_HOME/$_HI_ROOT are baked in rather than inherited: vhs starts a bare
  # shell, and on a machine where /usr/bin/hi points at some other install (or
  # a login profile exports its own $_HI_HOME) an inherited one renders the
  # wrong tree - silently, and the GIF is the only place it would show.
  case "$shell" in
  bash)
    rc_sed "$_HI_DEMO_DIR/clientrc.bash" <<'EOF'
export _HI_HOME='@HOME@' _HI_ROOT='@ROOT@'
export _HI_WHOAMI_CACHE='@USER@' _HI_HOSTNAME_CACHE='@HOST@'
# Unconditional, and it has to be: generate.sh sources common/core.sh, which
# exports $_HI_CONFIG_DIR, and vhs hands that environment straight to this
# shell - so anything conditional here would read the renderer's own overlay
# and silently drop this demo's. Ahead of the rc, which is what sources it.
export _HI_CONFIG_DIR='@CONFIG@'
source "$_HI_ROOT/common/bash.sh"
# hi rebuilds its prompt on every draw, so the identity goes in after each;
# a prompt hi left alone is set once
if declare -F __hi_ps1 >/dev/null; then
  _hi_demo_ps1() {
    __hi_ps1
    PS1="${PS1//\\u/@USER@}"
    PS1="${PS1//\\h/@HOST@}"
  }
  PROMPT_COMMAND=_hi_demo_ps1
else
  PS1="${PS1//\\u/@USER@}"
  PS1="${PS1//\\h/@HOST@}"
fi
EOF
    ;;
  zsh)
    rc_sed "$_HI_DEMO_DIR/clientrc.zsh" <<'EOF'
export _HI_HOME='@HOME@' _HI_ROOT='@ROOT@'
export _HI_WHOAMI_CACHE='@USER@' _HI_HOSTNAME_CACHE='@HOST@'
# unconditional, for the reason the bash rc spells out
export _HI_CONFIG_DIR='@CONFIG@'
source "$_HI_ROOT/common/zsh.zsh"
# %n reads $USERNAME, which zsh will not let a script reassign, so both escapes
# are substituted out of the finished prompt instead, hi's or the stock one.
# zsh builds PS1 once and updates the git segment through a variable, so once
# is enough.
PS1="${PS1//\%n/@USER@}"
PS1="${PS1//\%m/@HOST@}"
EOF
    ;;
  fish)
    rc_sed "$_HI_DEMO_DIR/clientrc.fish" <<'EOF'
set -gx _HI_HOME '@HOME@'
set -gx _HI_ROOT '@ROOT@'
set -gx _HI_WHOAMI_CACHE '@USER@'
set -gx _HI_HOSTNAME_CACHE '@HOST@'
set -gx USER '@USER@'
# unconditional, for the reason the bash rc spells out
set -gx _HI_CONFIG_DIR '@CONFIG@'
function prompt_hostname
  echo '@HOST@'
end
# fish's own prompt over the one vhs defined: from its file, or out of the
# binary on a fish that embeds its functions. hi reads the embedded one as
# the user's own, so a fish client that wants hi's prompt names `hi` in
# $_HI_PROMPT_TOOL.
if test -f $__fish_data_dir/functions/fish_prompt.fish
  source $__fish_data_dir/functions/fish_prompt.fish
else
  status get-file functions/fish_prompt.fish | source
end
source "$_HI_ROOT/common/config.fish"
EOF
    ;;
  esac
  # generate.sh --version: the rc just sourced un-exports every inherited
  # _HI_* but the child roster (HI.47), $_HI_RELEASE included, and the tape's
  # `hi` is paths.sh's alias, not the shim - so the version is re-exported
  # here, after the rc, where the alias's hi.sh will inherit it and ship it
  # to the target. Nothing when the render carries no version.
  if [ -n "${_HI_RELEASE:-}" ]; then
    case "$shell" in
    fish) printf "set -gx _HI_RELEASE '%s'\n" "$_HI_RELEASE" >>"$_HI_DEMO_DIR/clientrc.fish" ;;
    *) printf "export _HI_RELEASE='%s'\n" "$_HI_RELEASE" >>"$_HI_DEMO_DIR/clientrc.$shell" ;;
    esac
  fi
}

# The run demo's stage: one target per backend, reached from a throwaway $HOME
# that carries the ssh host's port and key and the kind cluster's kubeconfig -
# the two things a bare `hi <name> <cmd>` reads out of $HOME.
function up_run() {
  up_ssh deploy web-1 || return 1
  demo_ssh_config_live web-1:
  up_container docker db-prod tools deploy || return 1
  up_nomad || return 1
  up_kube || return 1
  mkdir -p "$_HI_DEMO_DIR/home/.kube"
  kind get kubeconfig --name hi-demo >"$_HI_DEMO_DIR/home/.kube/config"
}

# demo_drop <name> - the keep demo's dropped link, cut from the box's end the
# way tests/targets/ssh_keep_test.sh cuts one: once the tape's backfill runs
# on <name>, sshd's process for the connection is killed and the client's ssh
# sees it close. Started in the background by keep.tape's Hide block, before
# the connect, so it waits on the job rather than on a clock.
function demo_drop() {
  local i=0
  demo_step "drop: waiting for the backfill on $1"
  # the bracket keeps the pattern from matching its own grep's command line
  until docker exec "$1" sh -c 'grep -qs "[b]ackfill" /proc/[0-9]*/cmdline'; do
    i=$((i + 1))
    if ((i >= 120)); then
      echo "drop: no backfill ran on $1 in 120s" >&2
      return 1
    fi
    sleep 1
  done
  # reading time: a few batches print before the link goes
  sleep 5
  demo_step "drop: cutting the link to $1"
  # shellcheck disable=SC2016 # the container's sh expands it
  docker exec "$1" sh -c 'n=0
    for f in $(grep -ls "@pt[s]/" /proc/[0-9]*/cmdline); do
      f=${f#/proc/}
      kill "${f%/cmdline}" && n=1
    done
    [ "$n" = 1 ]' || {
    echo "drop: no ssh connection to $1 to cut" >&2
    return 1
  }
}

# One of everything, at once - the completion demo's whole subject is that
# `hi <TAB>` answers from every backend in one list, which is the one thing no
# other fixture sets up: they each bring up the single target their tape
# connects to.
#
# Composed from the existing up_* rather than written fresh, so the names in the
# completion pane are the ones the other GIFs already use and nothing here
# can drift from them. The two container names are picked to *not* collide with
# demo_ssh_config_live's hosts: `db-prod` is an ssh host in that roster, and a
# pane listing it twice - once ssh, once docker - reads as a bug rather than as
# the feature it actually is.
#
# No ssh backend. The ssh rows come from the config file demo_ssh_config_live
# writes, which is all targets.sh reads for them (its `emit_targets` awks the
# file), so a running sshd would cost four minutes of image build and change
# nothing on screen.
function up_complete() {
  demo_ssh_config_live
  up_container docker cache-1 zsh || return 1
  up_container podman edge-1 fish || return 1
  up_nomad || return 1
  up_kube || return 1
}

# The label, not a list of names: a name list has to be edited in step with
# every fixture and silently leaks the one somebody forgot, where the label is
# on every container up_container and up_ssh start. Both backends, because a
# render can crash between docker's fixtures and podman's.
function demo_down() {
  local backend ids
  for backend in docker podman; do
    command -v "$backend" >/dev/null 2>&1 || continue
    ids="$("$backend" ps -aq --filter label=hi.demo=1 2>/dev/null || true)"
    # shellcheck disable=SC2086 # ids is a list of container IDs, split on purpose
    [ -n "$ids" ] && "$backend" rm -f $ids >/dev/null 2>&1
  done
  # The agent, by its pid file and then by the pattern that started it. The
  # second half is not belt and braces: demo_down deletes $_HI_DEMO_DIR itself
  # and generate.sh runs a teardown between every tape, so an agent started
  # after the first `down` of a run has no pid file left to reap it by, and
  # without the pattern fallback it would survive a whole render unreaped. The
  # job cannot stand in for the pid either - the first teardown purges it,
  # leaving an agent that is still running and no longer serving anything.
  #
  # So it is the same sweep up_nomad does on the way in, which is what makes it
  # fair: a dev agent is already something the fixtures claim rather than share,
  # and this takes nothing on the way out that they would not have taken on the
  # way in.
  #
  # One live edge, found the hard way: `pkill -f` matches a whole command line,
  # so a shell that merely *mentions* the pattern - a person pasting this line
  # into a terminal, a script quoting it - is killed by its own teardown. Real
  # enough to write down, and not worth a narrower pattern: `nomad agent -dev`
  # is already the most specific string there is for the thing being reaped.
  if [ -f "$_HI_DEMO_DIR/nomad.pid" ]; then
    nomad job stop -purge hi-demo >/dev/null 2>&1 || true
    kill "$(cat "$_HI_DEMO_DIR/nomad.pid")" 2>/dev/null || true
  fi
  pkill -f 'nomad agent -dev' 2>/dev/null || true
  if kind get clusters 2>/dev/null | grep -x hi-demo >/dev/null; then
    kind delete cluster --name hi-demo >/dev/null 2>&1 || true
  fi
  rm -rf "$_HI_DEMO_DIR" /tmp/hi-demo.log
}

mkdir -p "$_HI_DEMO_DIR"
case "${1:-}:${2:-}" in
# Client identities, chosen per tape rather than taken from the renderer: a
# person at their own laptop or desktop, reaching a box that is less their
# own. Six of the eight leave that machine alone (_HI_DISABLE_LOCAL, or the
# prompt off at both ends), so it shows its distro's stock prompt and hi's
# begins at the target; demo and colors keep hi's prompt at home, and name
# `hi` in _HI_PROMPT_TOOL so a prompt program the renderer happens to have
# installed draws at neither end.
up:packages)
  # The homelab tinkerer: sam, from an ubuntu laptop, into the two boxes under
  # the stairs. The distro's prompt at every stop (hi's is off, so the nas
  # shows debian's and the pihole Raspberry Pi OS's), the whole header with
  # every address shown (_HI_IP_HIDE=none - the default would drop the docker
  # bridge these containers stand in for a LAN with), and the check as a
  # diagnosis: the overlay below is the homelab toolbox, and the two boxes
  # answer it very differently - the nas has most of it, the pihole almost
  # none.
  client_rc bash sam laptop ubuntu
  demo_settings <<'EOF'
export _HI_DISABLE_PROMPT='1'
export _HI_IP_HIDE='none'
export _HI_PACKAGES_GROUPS='core useful'
EOF
  demo_overlay packages <<'EOF'
# the homelab toolbox, and how loudly to miss each piece
[core]
git = []
vim = ["nano"]
rsync = []
curl = []

[useful]
htop = []
tmux = []
smartctl = []
EOF
  up_container docker nas tools admin
  # shellcheck disable=SC2016 # the prompt's own text, never expanded
  up_container docker pihole debian pi \
    '${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w \$\[\033[00m\] '
  ;;
up:editors)
  # The developer on a shared dev box: maya, zsh on her mac, into her account
  # on the team's debian, where starship is installed. Her mac is left as it
  # is (_HI_DISABLE_LOCAL), so it shows macOS's stock prompt. The compact
  # header preset, and the prompt handed to starship (_HI_PROMPT_TOOL) - hi
  # keeps the header, the editors, and the aliases; the prompt is hers. The
  # sudo alias (_HI_SUDO_ALIAS), so `sudo vim` opens on her vimrc too, and the
  # git plugin, off by default, switched on (_HI_PLUGINS_ON) so her aliases
  # and identity ride without her keys.
  client_rc zsh maya mbp macos
  demo_settings <<'EOF'
export _HI_DISABLE_LOCAL='1'
export _HI_HEADER_ORDER='banner utc version localtime gitid containers jobs pods greeting'
export _HI_PROMPT_TOOL='starship'
export _HI_SUDO_ALIAS='1'
export _HI_PLUGINS_ON='git'
EOF
  # hi ships no editor configs, so the demo carries its own through the
  # overlay, the way a user's would ride
  demo_overlay vim/vimrc <"$_HI_ROOT/docs/tapes/editors/vimrc"
  demo_overlay nano/nanorc <"$_HI_ROOT/docs/tapes/editors/nanorc"
  # the credential helper is there to stay home: the git dialect strips it.
  # lg never pages, or the tape's `exit` lands in less
  demo_overlay git/config <<'EOF'
[user]
  name = Maya
  email = maya@example.com
[alias]
  st = status -sb
  lg = log --oneline --graph --decorate -5
[pager]
  lg = false
[credential]
  helper = osxkeychain
EOF
  up_container docker dev-box tools maya
  ;;
up:overlay)
  # The operator: rio, fish on a workstation, left as it is (_HI_DISABLE_LOCAL,
  # so fish's own prompt), into a docker box and a podman box, where the
  # prompt is hi's (`hi` in _HI_PROMPT_TOOL). The header trimmed to what an
  # operator looks at - clocks, the backend counts, the check - painted with
  # a blue-to-red ramp of its own. No throwaway $HOME here: podman lives
  # under the real one.
  client_rc fish rio workstation
  demo_settings <<'EOF'
export _HI_DISABLE_LOCAL='1'
export _HI_PROMPT_TOOL='hi'
export _HI_HEADER_ORDER='banner utc localtime containers jobs pods check greeting'
export _HI_TOOL_ALIASES='1'
EOF
  # the ramp, on the tree's pins: a colors file of one's own replaces the tree's
  {
    cat "$_HI_ROOT/config/colors"
    printf '\n[palette]\ninstalled = ["blue", "cyan", "brblue", "brcyan"]\nmissing   = ["yellow", "bryellow", "red", "brred"]\n'
  } | demo_overlay colors
  # The demo's subject: a new alias and a redefinition of the shipped `cat`
  # over the binary hi resolved (the opt-in above is what resolves it), in
  # the POSIX+fish subset common/aliases.sh
  # says the file has to stay in. Both are in effect in a bash session and a
  # fish one, which is what the tape shows.
  demo_overlay aliases.sh <<'EOF'
# ~/.config/say-hi/aliases.sh - sourced on every target, in every shell
alias dfh='df -h /'
alias cat="$_HI_CAT_BIN -P --theme Nord --style grid"
EOF
  up_container docker db-prod tools deploy
  up_container podman edge-1 fish-bash ops
  ;;
up:complete)
  # The one demo whose subject is the *client* alone - nothing is connected to,
  # so the fixture exists only to be listed. fish for the client because its
  # pager is the one shell that renders targets.sh's second column, which is
  # what makes a still frame carry the idea.
  #
  # Its configuration: _HI_TARGETS_TTL=0. targets.sh caches its sweep for 5s in
  # $XDG_RUNTIME_DIR, which the renderer shares with every other shell on their
  # box - so a TAB landing inside a stale window would render *their* containers
  # into the GIF. 0 is the one value that cannot, and on a demo whose subject is
  # the sweep it is the honest setting anyway.
  #
  # The workstation is left as it is (_HI_DISABLE_LOCAL): the completion is
  # hi's either way, and the prompt above the pane is fish's own.
  client_rc fish rio workstation
  demo_settings <<'EOF'
export _HI_DISABLE_LOCAL='1'
export _HI_TARGETS_TTL='0'
EOF
  up_complete
  ;;
up:colors)
  # The sysadmin: kai, bash on an ubuntu laptop, into two fish boxes. hi's
  # prompt at home too, since the colors are the subject (`hi` in
  # _HI_PROMPT_TOOL). This demo's configuration is the `colors` overlay
  # up_colors writes, a hex scheme (atom's one dark) the preview and both
  # sessions paint with, a short header, and a two-line fish prompt of kai's
  # own - all in the overlay, so all of it rides to both boxes. A prod host
  # also reads settings.prod.sh, whose longer header is the tag file's
  # visible difference. The tape exports a throwaway $HOME as well, for the
  # ssh config the preview and the two sessions read, and COLORTERM, which
  # vhs's shell does not set.
  client_rc bash kai ops-laptop ubuntu
  demo_settings <<'EOF'
export _HI_PROMPT_TOOL='hi'
export _HI_HEADER_ORDER='banner gitid uptime greeting'
EOF
  demo_overlay settings.prod.sh <<'EOF'
#!/bin/sh
# prod: what the box is, how long it has been up, and who can get in
export _HI_HEADER_ORDER='banner os uptime auth pub greeting'
EOF
  # the boxes' login shell is fish, and this config.fish is sourced after hi's,
  # so the prompt below replaces hi's fish_prompt while reusing the colors hi
  # resolved for user and host (docs/SETTINGS.md, "Your own prompt") - the
  # tagged red and green still land, in someone else's prompt
  demo_overlay config.fish <<'EOF'
# ~/.config/say-hi/config.fish - a prompt of my own, on hi's colors
function fish_prompt
  printf '%s%s%s@%s%s%s %s%s%s\n> ' (set_color $fish_color_user) $USER (set_color normal) \
    (set_color $fish_color_host) (prompt_hostname) (set_color normal) \
    (set_color cyan) (prompt_pwd) (set_color normal)
end
EOF
  up_colors
  ;;
up:run)
  # The researcher: chen, zsh on a fedora thinkpad left as it is
  # (_HI_DISABLE_LOCAL), running an alias of their own across the cluster's
  # backends.
  client_rc zsh chen thinkpad fedora
  # a one-off command draws no header, so nothing a knob would show; the TTL
  # is up:complete's, for up:complete's reason
  demo_settings <<'EOF'
export _HI_DISABLE_LOCAL='1'
export _HI_TARGETS_TTL='0'
EOF
  # The subject: a one-off command runs after the aliases load, so the alias
  # works on every target, the bash-less pod's aliases-only tier included.
  # No quote inside the body: the POSIX+fish subset common/aliases.sh keeps.
  demo_overlay aliases.sh <<'EOF'
# ~/.config/say-hi/aliases.sh - sourced on every target, in every shell
alias distro='uname -n && sed -n s/^PRETTY_NAME=//p /etc/os-release'
EOF
  up_run
  ;;
up:demo)
  # The README's top GIF: ivy, bash on an arch workstation, on call for a
  # web host whose site answers 502. Her aliases ride in (the overlay's
  # aliases.sh), so a box she never set up already knows `site`, `errs`,
  # and `restart`; her vimrc rides too, and the sudo alias keeps it under
  # `sudo vim`. The box is systemd's, so the restart is a real one. Stock
  # otherwise but for the prompt, `hi` at both ends whatever prompt program
  # the renderer has.
  client_rc bash ivy workshop arch
  demo_settings <<'EOF'
export _HI_PROMPT_TOOL='hi'
export _HI_SUDO_ALIAS='1'
EOF
  # No quote inside a body: the POSIX+fish subset common/aliases.sh keeps.
  demo_overlay aliases.sh <<'EOF'
# ~/.config/say-hi/aliases.sh - sourced on every target, in every shell
alias site='curl -sI localhost | head -n 1'
alias errs='sudo tail -n 1 /var/log/nginx/error.log'
alias restart='sudo nginx -t -q && sudo systemctl restart nginx && systemctl is-active nginx'
EOF
  demo_overlay vim/vimrc <"$_HI_ROOT/docs/tapes/editors/vimrc"
  up_container docker web-prod web deploy
  ;;
up:keep)
  # The on-call engineer: noor, zsh on a macbook left as it is
  # (_HI_DISABLE_LOCAL), on hotel wifi, into the prod database box to run a
  # backfill that must outlive the link. The box has tmux, so `hi --keep`
  # runs the session in it; `fixtures.sh drop` cuts the link mid-job. A short
  # header, so the pane has the rows.
  client_rc zsh noor air macos
  demo_settings <<'EOF'
export _HI_DISABLE_LOCAL='1'
export _HI_HEADER_ORDER='banner utc localtime uptime greeting'
EOF
  up_ssh deploy db-prod
  demo_ssh_config_live db-prod:prod
  ;;
drop:?*) demo_drop "$2" ;;
down:) demo_down ;;
*)
  echo "usage: fixtures.sh up <demo|packages|editors|overlay|colors|keep|complete|run> | drop <name> | down" >&2
  exit 1
  ;;
esac
