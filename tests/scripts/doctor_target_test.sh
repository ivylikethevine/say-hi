#!/usr/bin/env bash
# scripts/doctor.sh's target section (scripts/doctor_target.sh) and its install
# section.
# A part of doctor_test.sh, a suite of its own so the Windows shards split them.
# The preamble's source line is doctor_test.sh's - it sources the harness, and
# holds the helpers the parts share (GLOSSARY: HI.34).
#
# GLOSSARY: HI.30 + HI.34
# shellcheck disable=SC2329,SC2317
set -euo pipefail

_HI_DOCTOR_PART=target
# shellcheck source=./doctor_test.sh
source "${BASH_SOURCE[0]%/*}/doctor_test.sh"

# _hi_doc_target [NAME=VALUE...] <target> - doctor_target on the shims, no ssh config
function _hi_doc_target() {
  PATH="$_HI_DOC_PATH" _HI_SSH_CONFIG=/nonexistent doctor_target "$@"
}

# the folded-in rc check: each rc or overlay file through its parser,
# one row each, with the same skip rule install.sh's pre-flight has
function test_config_rows_parse_the_files() {
  local got
  local dir="$_HI_WORKDIR/cfgrows" out
  mkdir -p "$dir"
  printf 'alias ll="ls -l"\n' >"$dir/good.bash"
  printf 'if [ 1 ]; then\n' >"$dir/bad.bash"
  out="$(_hi_doc_rows doctor_config_row good "$dir/good.bash" bash -n)" || _hi_why dir || return 1
  [[ "$out" == *"good"*"parses (bash)"* ]] || _hi_why out || return 1
  out="$(_hi_doc_rows doctor_config_row bad "$dir/bad.bash" bash -n)" || _hi_why dir || return 1
  [[ "$out" == *"bad"*"has issues (bash)"* ]] || _hi_why out || return 1
  got="$(_hi_doc_rows doctor_config_row gone "$dir/missing.bash" bash -n)"
  [ -z "$got" ] || _hi_why got dir || return 1
  got="$(_hi_doc_rows doctor_config_row noparser "$dir/good.bash" no-such-parser-anywhere -n)"
  [ -z "$got" ] || _hi_why got dir
}

function test_target_resolves_a_running_container() {
  local out
  out="$(_hi_doc_target runningbox)"
  [[ "$out" == *"resolves"*"docker container"* ]] || _hi_why out
}

# ssh options on the line (-p 2222) mean nothing to a container, and the
# report says it ignored them rather than dropping them silently
function test_target_says_ssh_options_skip_a_container() {
  local out
  out="$(
    _HI_DOC_SSHARGS=(-p 2222)
    HI_FAKE_TOOLS="base64 tar-z bash sh " _hi_doc_target runningbox
  )"
  [[ "$out" == *"ignored - -p 2222 apply only to an ssh target, and this one resolved to docker container"* ]] ||
    _hi_because "report: $out"
}

# A container reports the tier an ssh target does, not just the `resolves`
# row, and the same wire figure, since it takes the same script. bash present
# is the full tier; the interesting case is the other one.
function test_container_target_reports_the_full_tier() {
  local out
  out="$(HI_FAKE_TOOLS="base64 tar-z bash sh " _hi_doc_target runningbox)"
  [[ "$out" == *"session"*"full"* && "$out" == *install*"each session"* ]] || _hi_why out
}

# no bash means the session drops into the best of the ladder with hi's
# aliases - the report has to name which shell that is, since that is the
# whole question somebody runs this to answer
function test_container_target_names_the_fallback_shell() {
  local out
  out="$(HI_FAKE_TOOLS="base64 tar-z ash sh " _hi_doc_target runningbox)"
  [[ "$out" == *"aliases only"* && "$out" == *"lands in ash"* ]] || _hi_why out
}

# base64 but no shell on the whole ladder: there is nowhere for a session to
# land, and the row says so rather than naming an empty fallback
function test_container_target_flags_no_known_shell() {
  HI_FAKE_TOOLS="base64 tar-z " _hi_says "no shell hi knows" _hi_doc_target runningbox
}

# a container that answers nothing is not running, and saying so beats an empty
# inventory row that reads as "it has nothing installed"
function test_container_target_flags_a_silent_target() {
  HI_FAKE_TOOLS="" _hi_says "not running" _hi_doc_target runningbox
}

function test_target_falls_through_to_ssh() {
  local out
  out="$(HI_FAKE_TOOLS="base64 tar-z bash " _hi_doc_target unknownbox)"
  [[ "$out" == *"nothing matched"* && "$out" == *"connect"*ok* ]] || _hi_why out
}

# a host tagged by the name of its config.d file: the row names the file, and
# that tag's settings file is the one read; a tag a line wrote has no such row
function test_target_names_the_config_d_file_a_tag_is_from() {
  local h="$_HI_WORKDIR/doc-configd" out
  mkdir -p "$h/.ssh/config.d" "$h/overlay"
  printf 'Include config.d/*\n' >"$h/.ssh/config"
  printf 'Host web1\n\n# Tags: prod\nHost db1\n' >"$h/.ssh/config.d/acme"
  : >"$h/overlay/settings.acme.sh"
  unset _HI_TAG_NAME
  out="$(PATH="$_HI_DOC_PATH" HOME="$h" _HI_SSH_CONFIG="$h/.ssh/config" \
    _HI_CONFIG_DIR="$h/overlay" HI_FAKE_TOOLS="base64 tar-z bash " doctor_target web1)"
  [[ "$out" == *"acme - the name of ~/.ssh/config.d/acme"* && "$out" == *"settings.acme.sh - read over settings.sh"* ]] ||
    _hi_why out h || return 1
  unset _HI_TAG_NAME
  out="$(PATH="$_HI_DOC_PATH" HOME="$h" _HI_SSH_CONFIG="$h/.ssh/config" \
    _HI_CONFIG_DIR="$h/overlay" HI_FAKE_TOOLS="base64 tar-z bash " doctor_target db1)"
  [[ "$out" != *"the name of"* ]] || _hi_why out h
}

# a host tagged by ssh's own Tag line in its block: the row says so, and
# that tag's settings file is the one read
function test_target_names_the_tag_line_a_tag_is_from() {
  local h="$_HI_WORKDIR/doc-tagline" out
  mkdir -p "$h/.ssh" "$h/overlay"
  printf 'Host kw\n  Tag native\n' >"$h/.ssh/config"
  : >"$h/overlay/settings.native.sh"
  unset _HI_TAG_NAME
  out="$(PATH="$_HI_DOC_PATH" HOME="$h" _HI_SSH_CONFIG="$h/.ssh/config" \
    _HI_CONFIG_DIR="$h/overlay" HI_FAKE_TOOLS="base64 tar-z bash " doctor_target kw)"
  [[ "$out" == *"native - its block's Tag line"* && "$out" == *"settings.native.sh - read over settings.sh"* ]] ||
    _hi_why out h
}

# --use docker forces the arm and skips the probe chain entirely: "ghostbox" would
# fall through to ssh unforced (nothing answers for it), but a forced backend
# reports it as a container without ever asking whether one is running.
function test_target_honors_a_forced_backend() {
  local out
  out="$(HI_FAKE_TOOLS="base64 tar-z bash sh " _HI_DOC_BACKEND=docker _hi_doc_target ghostbox)"
  [[ "$out" == *"resolves"*"docker container"*"forced by --use docker"* && "$out" != *checked* ]] || _hi_why out
}

# a container reads its backend's file and a pod its context's and
# namespace's after it; an ssh host reads none of them
function test_target_names_a_backend_s_tag_files() {
  local h="$_HI_WORKDIR/doc-backend-tags" out
  mkdir -p "$h/overlay"
  : >"$h/overlay/settings.docker.sh"
  : >"$h/overlay/settings.kube.sh"
  : >"$h/overlay/settings.ns1.sh"
  out="$(HI_FAKE_TOOLS="base64 tar-z bash sh " _HI_DOC_BACKEND=docker _HI_CONFIG_DIR="$h/overlay" _hi_doc_target ghostbox)"
  [[ "$out" == *"tags"*"docker - its backend's word"* && "$out" == *"tag settings"*"settings.docker.sh - read over settings.sh for this docker container"* ]] ||
    _hi_because "a container: $out" || return 1
  out="$(HI_FAKE_TOOLS="base64 tar-z bash sh " _HI_DOC_BACKEND=kube _HI_CONFIG_DIR="$h/overlay" _hi_doc_target ctx1:ns1:pod1)"
  [[ "$out" == *"tags"*"kube ctx1 ns1 - its backend's word, then its context and namespace"* &&
    "$out" == *"tag settings"*"settings.kube.sh settings.ns1.sh - read over"* && "$out" != *"settings.docker.sh"* ]] ||
    _hi_because "a pod: $out" || return 1
  unset _HI_TAG_NAME
  out="$(HI_FAKE_TOOLS="base64 tar-z bash sh " _HI_DOC_BACKEND=ssh _HI_CONFIG_DIR="$h/overlay" _hi_doc_target web1)"
  [[ "$out" != *"settings.kube.sh"* && "$out" != *"settings.docker.sh"* ]] || _hi_because "an ssh host: $out"
}

# a family member with no flag row of its own was forced through --use, and
# the report says so in the user's own spelling
function test_target_names_use_for_a_rowless_member() {
  local out
  out="$(HI_FAKE_TOOLS="base64 tar-z bash sh " _HI_DOC_BACKEND=nerdctl _hi_doc_target ghostbox)"
  [[ "$out" == *"resolves"*"nerdctl container"*"forced by --use nerdctl"* && "$out" != *checked* ]] || _hi_why out
}

# --use ssh overrides the other way too: "runningbox" answers docker's predicate
# (test_target_resolves_a_running_container relies on exactly that), and a
# forced --use ssh has to win over it rather than the roster ever being asked.
function test_forced_ssh_overrides_a_real_container() {
  local out
  out="$(HI_FAKE_TOOLS="base64 tar-z bash " _HI_DOC_BACKEND=ssh _hi_doc_target runningbox)"
  [[ "$out" == *"resolves"*"ssh host (forced by --use ssh)"* && "$out" == *"connect"*ok* ]] || _hi_why out
}

# every session ships the tree, so the install row is the wire figure - a
# say-hi the target happens to have is not read from here
function test_ssh_target_reports_the_wire_cost() {
  local out
  out="$(PATH="$_HI_DOC_PATH" \
    HI_FAKE_TOOLS="base64 tar-z bash " _hi_doc_rows doctor_transport_target ssh somewhere)"
  [[ "$out" == *install*"each session"* ]] || _hi_why out
}

# A plugin's `needs` holds the target's tool to a version: the probe asks the
# first of the plugin's commands the target has, reading the first line of its
# --version that holds a version (eza's second), and the row warns below the
# plugin's, naming the file that rides; a tool the target lacks gets no row
function test_target_holds_a_tool_to_its_plugins_needs() {
  local bin real sh out probe pair a b lt
  bin="$_HI_WORKDIR/needsbin"
  _hi_script "$bin/eza" '#!/bin/sh' "printf 'eza - a modern ls\nv0.18.2 [+git]\n'"
  _hi_script "$bin/helix" '#!/bin/sh' "printf 'helix 25.01 (abc)\n'"
  real="$(_hi_real_path needsreal awk)"
  sh="$(command -v sh)"
  out="$(
    _HI_PLUGIN_NEEDS=("eza|eza|0.19.2" "hx|hx helix|24.7" "gone|gone|1.0")
    function _hi_doctor_needs_rides() { printf '%s/theme.yml' "$1"; }
    probe="$(PATH="$bin:$real" "$sh" -c "$(_hi_doctor_needs_snippet)")"
    _hi_doc_rows _hi_doctor_needs_rows "$probe"
  )"
  [[ "$out" == *"eza 0.18.2 is older than the 0.19.2 its files need - eza/theme.yml rides but is not read"* ]] ||
    _hi_because "no warning for eza: $out" || return 1
  [[ "$out" == *"helix 25.01 - its files need 24.7"* ]] || _hi_because "no row for helix: $out" || return 1
  [[ "$out" != *gone* ]] || _hi_because "a row for a tool the target lacks: $out" || return 1
  for pair in 0.18.2:0.19.2:0 1.0:1.0.1:0 2.9:2.10:0 1.0.0:1.0:1 2.10:2.9:1 08:7:1; do
    IFS=: read -r a b lt <<<"$pair"
    if _hi_version_lt "$a" "$b"; then [ "$lt" = 0 ]; else [ "$lt" = 1 ]; fi ||
      _hi_because "_hi_version_lt $a $b returned the wrong answer" || return 1
  done
}

function test_ssh_target_flags_a_missing_base64() {
  PATH="$_HI_DOC_PATH" HI_FAKE_TOOLS="bash " _hi_says "no base64" _hi_doc_rows doctor_transport_target ssh somewhere
}

# armor but no tar that reads gzip: the tree cannot unpack, and the row says
# so in the boot probe's words
function test_ssh_target_flags_a_missing_tar() {
  local out
  out="$(PATH="$_HI_DOC_PATH" HI_FAKE_TOOLS="base64 bash sh " _hi_doc_rows doctor_transport_target ssh somewhere)"
  [[ "$out" == *"no tar that reads gzip"* && "$out" != *"full - bash is there"* ]] || _hi_why out
}

function test_ssh_target_flags_a_missing_bash() {
  local out
  out="$(PATH="$_HI_DOC_PATH" HI_FAKE_TOOLS="base64 tar-z sh " _hi_doc_rows doctor_transport_target ssh somewhere)"
  [[ "$out" == *"no bash"* && "$out" == *"aliases only"* ]] || _hi_why out
}

# The connect-FAILED branch itself - every case above uses _hi_doctor_shims'
# always-succeeding ssh, so nothing exercises the row this section exists for
# most: "why won't ssh connect". A dedicated failing ssh, not the shared shim.
function test_ssh_target_reports_a_connect_failure() {
  local bin="$_HI_WORKDIR/sshfail.bin" out
  _hi_script "$bin/ssh" '#!/bin/sh' 'echo "Permission denied (publickey)." >&2' 'exit 255'
  out="$(
    # shellcheck disable=SC2030 # lives and dies in this $( )
    PATH="$bin:$(_hi_real_path sshfail-tools mktemp date rm cat sh bash awk grep sed printf wc tr sleep)"
    _HI_DOC_BAD=0
    _hi_doc_rows doctor_transport_target ssh somewhere
    echo "bad=$_HI_DOC_BAD"
  )"
  [[ "$out" == *"FAILED after"* ]] || _hi_why out || return 1
  [[ "$out" == *"Permission denied"* ]] || _hi_why out || return 1
  [[ "$out" == *'bad=1'* ]] || _hi_why out
}

# the text report's closing line: green with nothing to say, red with the
# count when a row went bad - and that count is the exit code
function test_a_finding_turns_the_closing_line_red_and_is_the_exit_code() {
  local out rc=0
  out="$(_hi_doctor_run somehost)" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"1 finding(s) above in red"* ]] || _hi_why rc out
}

# --plain is accepted on the text report too, and is not read as a target
function test_plain_flag_is_accepted_on_the_text_report() {
  local out rc=0
  out="$(_hi_doctor_run --plain)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"Nothing looks broken"* && "$out" != *"Target: --plain"* ]] || _hi_why rc out
}

# The install section, against a $HOME staged per case: doctor.sh runs as a
# program (rc.sh's roster is a source-time snapshot of $HOME's rc paths, so
# an in-process call would read this suite's own home). Text report, on the
# toolbox PATH - no zsh, no fish, no hi - plus whatever env a case adds (a
# PATH among it replaces the toolbox one).
# _hi_doctor_install_out <home> [NAME=VALUE...] - the report, exit status kept
function _hi_doctor_install_out() {
  local home="$1"
  shift
  mkdir -p "$home"
  _hi_run_said --both "doctor.sh at ${home##*/}" env PATH="$_HI_DOC_PATH" "$@" HOME="$home" \
    _HI_SSH_CONFIG=/nonexistent _HI_CONFIG_DIR="$_HI_WORKDIR/nocfg" "$_HI_DOCTOR"
}

# _hi_wired_line <dialect> [home] - one marker-tagged _HI_HOME line, as
# install.sh writes it
function _hi_wired_line() {
  printf '%-45s %s\n' "$(tmpdir_line "$@")" "$_HI_MARKER"
}

# _hi_wired_block <line...> - <line...> marker-tagged, as install.sh writes
# them
function _hi_wired_block() {
  local block
  rc_tagged block "$@"
  printf '%s' "$block"
}

# _hi_rc_block <shell> <tree_rc> <dialect> - the block this hi writes
function _hi_rc_block() {
  local -a lines=()
  local line
  while IFS= read -r line; do lines+=("$line"); done < <(rc_lines "$@")
  _hi_wired_block "${lines[@]}"
}

function test_install_section_reports_a_wired_shell() {
  local home="$_HI_WORKDIR/inst-wired" out
  mkdir -p "$home"
  _hi_rc_block bash "$_HI_BASHRC" sh >"$home/.bashrc"
  out="$(_hi_doctor_install_out "$home")" || _hi_why home || return 1
  # the install section alone: the whole report runs past what _hi_why shows
  [[ "$out" == *"~/.bashrc is wired to this tree"* && "$out" != *"lines this hi writes"* ]] ||
    _hi_because "the install section: $(printf '%s\n' "$out" | sed -n '/The install/,$p')"
}

# the blocks an older hi wrote name this tree, so only a comparison with
# rc_lines tells them apart: bash's `return` guard and fish's bare
# is-interactive block (a parse error on fish 3.0-3.3), each against the
# current block passing. fish is a shim: present is all the row asks.
# shellcheck disable=SC2153 # $_HI_FISH_CONFIG is paths.sh's
function test_install_section_names_an_older_hi_block() {
  local home="$_HI_WORKDIR/inst-old" bin out path fishrc
  bin="$home/bin"
  fishrc="$home/.config/fish/config.fish"
  path="$bin:$_HI_DOC_PATH"
  mkdir -p "${fishrc%/*}"
  _hi_script "$bin/fish" '#!/bin/sh' 'exit 0'
  # shellcheck disable=SC2016 # the old lines, verbatim
  _hi_wired_block "$(tmpdir_line sh)" '[[ $- != *i* ]] && return' "source \"$_HI_BASHRC\"" >"$home/.bashrc"
  _hi_wired_block "$(tmpdir_line fish)" 'if status is-interactive' "  source \"$_HI_FISH_CONFIG\"" end >"$fishrc"
  out="$(_hi_doctor_install_out "$home" PATH="$path" XDG_CONFIG_HOME="$home/.config")" || _hi_why out home path || return 1
  [[ "$out" == *"~/.bashrc is wired to this tree, but not with the lines this hi writes (hi --install refreshes them)"* &&
    "$out" == *"config.fish is wired to this tree, but not with the lines this hi writes"* ]] || _hi_why out || return 1
  _hi_rc_block bash "$_HI_BASHRC" sh >"$home/.bashrc"
  _hi_rc_block fish "$_HI_FISH_CONFIG" fish >"$fishrc"
  out="$(_hi_doctor_install_out "$home" PATH="$path" XDG_CONFIG_HOME="$home/.config")" || _hi_why out home path || return 1
  [[ "$out" == *"~/.bashrc is wired to this tree"* && "$out" == *"config.fish is wired to this tree"* &&
    "$out" != *"lines this hi writes"* ]] || _hi_why out
}

function test_install_section_flags_a_foreign_tree() {
  local home="$_HI_WORKDIR/inst-foreign" out rc=0
  mkdir -p "$home"
  _hi_wired_line sh /elsewhere >"$home/.bashrc"
  out="$(_hi_doctor_install_out "$home")" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"~/.bashrc names /elsewhere, this is $_HI_HOME"* ]] || _hi_why rc out
}

# an rc naming this tree by another path - a Homebrew keg's versioned one,
# where hi now writes the opt link - is this tree's, with lines to refresh
function test_install_section_knows_this_tree_by_another_path() {
  local home="$_HI_WORKDIR/inst-alias" out rc=0
  mkdir -p "$home"
  ln -s "$_HI_HOME" "$home/alias"
  _hi_wired_line sh "$home/alias" >"$home/.bashrc"
  out="$(_hi_doctor_install_out "$home")" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"~/.bashrc is wired to this tree, but not with the lines this hi writes"* ]] || _hi_why rc out
}

function test_install_section_warns_about_an_unwired_shell_and_a_missing_link() {
  local home="$_HI_WORKDIR/inst-bare" out rc=0
  mkdir -p "$home"
  : >"$home/.bashrc"
  out="$(_hi_doctor_install_out "$home" SHELL=/bin/bash)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"~/.bashrc has no hi lines"* ]] &&
    [[ "$out" == *"no ~/.local/bin/hi"* ]] && [[ "$out" == *"zsh"*"not installed here"* ]] || _hi_why rc out
}

# a shell that is here, but neither the login shell nor given an rc file, is
# left alone on purpose: a plain row, not a warning
function test_install_section_leaves_an_unused_shell_alone() {
  local home="$_HI_WORKDIR/inst-unused" out rc=0
  out="$(_hi_doctor_install_out "$home" SHELL=/bin/sh)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"not wired - not your login shell, and no ~/.bashrc (hi --install --shell bash wires it)"* ]] || _hi_why rc out
}

function test_install_section_reports_the_link() {
  local home="$_HI_WORKDIR/inst-link" out
  mkdir -p "$home/.local/bin"
  ln -sfn "$_HI_LAUNCHER" "$home/.local/bin/hi"
  out="$(_hi_doctor_install_out "$home")" || _hi_why home || return 1
  [[ "$out" == *"~/.local/bin/hi -> $_HI_LAUNCHER"* && "$out" == *"not on PATH"* ]] || _hi_why out
}

function test_install_section_flags_a_foreign_link() {
  local home="$_HI_WORKDIR/inst-badlink" out rc=0
  mkdir -p "$home/.local/bin"
  ln -sfn /bin/true "$home/.local/bin/hi"
  out="$(_hi_doctor_install_out "$home")" || rc=$?
  [ "$rc" -eq 1 ] && [[ "$out" == *"~/.local/bin/hi is not this tree's: /bin/true"* ]] || _hi_why rc out
}

# `hi` found on PATH and no ~/.local/bin/hi: a link to this tree's hi.sh
# needs no link of hi's own, and one to anything else is said
function test_install_section_reads_the_hi_on_path() {
  local home="$_HI_WORKDIR/inst-onpath" bin out path
  bin="$home/bin"
  path="$bin:$_HI_DOC_PATH"
  mkdir -p "$bin"
  ln -sfn "$_HI_LAUNCHER" "$bin/hi"
  out="$(_hi_doctor_install_out "$home" PATH="$path")" || _hi_why home path || return 1
  [[ "$out" == *"no ~/.local/bin/hi, none needed: ~/bin/hi runs this tree"* &&
    "$out" == *"hi on PATH is ~/bin/hi, and runs this tree"* ]] || _hi_why out || return 1
  _hi_script "$bin/other" '#!/bin/sh' 'exit 0'
  ln -sfn "$bin/other" "$bin/hi"
  out="$(_hi_doctor_install_out "$home" PATH="$path")" || _hi_why home path || return 1
  [[ "$out" == *"hi on PATH is ~/bin/hi, which runs ~/bin/other - not this tree"* ]] || _hi_why out
}

# _hi_darwin_login_row <home> <text> - the report for <home> on a macOS holds
# <text>. One doctor run a case: three in one took a slow runner past the
# traced rerun's limit, and failed there with nothing said.
function _hi_darwin_login_row() {
  local out rc=0
  out="$(_hi_doctor_install_out "$1" _HI_UNAME=Darwin)" || rc=$?
  [ "$rc" -eq 0 ] && [[ "$out" == *"$2"* ]] || _hi_because "exit $rc, no \"$2\" in: $out"
}

function test_install_section_warns_about_a_darwin_login_bash() {
  _hi_darwin_login_row "$_HI_WORKDIR/inst-darwin" "never reaches ~/.bashrc" || _hi_why
}

# a ~/.bash_login with no .bash_profile ahead of it is the file bash reads,
# and nobody's to edit: the row hands over the line instead
function test_install_section_hands_a_darwin_bash_login_the_line() {
  local home="$_HI_WORKDIR/inst-darwin-login"
  mkdir -p "$home"
  printf 'umask 022\n' >"$home/.bash_login"
  # shellcheck disable=SC2088 # the ~ is the report's own, for $HOME
  _hi_darwin_login_row "$home" "~/.bash_login, which never reaches ~/.bashrc - add to it: $_HI_BASH_PROFILE_LINE" || _hi_why home _HI_BASH_PROFILE_LINE
}

function test_install_section_passes_a_darwin_profile_that_reads_bashrc() {
  local home="$_HI_WORKDIR/inst-darwin-profile"
  mkdir -p "$home"
  printf '. ~/.bashrc\n' >"$home/.bash_profile"
  # shellcheck disable=SC2088 # the ~ is the report's own, for $HOME
  _hi_darwin_login_row "$home" "~/.bash_profile reads ~/.bashrc" || _hi_why home
}

function test_install_section_warns_on_a_zdotdir_mismatch() {
  local home="$_HI_WORKDIR/inst-zdot" out
  mkdir -p "$home/zdot"
  _hi_wired_line sh >"$home/.zshrc"
  out="$(_hi_doctor_install_out "$home" ZDOTDIR="$home/zdot")" || _hi_why home || return 1
  [[ "$out" == *"~/.zshrc has hi's lines, but zsh reads ~/zdot/.zshrc"* ]] || _hi_why out
}

# the reverse: a ~/.config/zsh/.zshrc left wired once nothing sets ZDOTDIR
function test_install_section_warns_on_a_stale_zdotdir_rc() {
  local home="$_HI_WORKDIR/inst-zstale" out
  mkdir -p "$home/.config/zsh"
  _hi_wired_line sh >"$home/.config/zsh/.zshrc"
  out="$(_hi_doctor_install_out "$home" XDG_CONFIG_HOME="$home/.config")" || _hi_why home || return 1
  [[ "$out" == *"~/.config/zsh/.zshrc has hi's lines, but zsh reads ~/.zshrc"* ]] || _hi_why out
}

function run_doctor_target_tests() {
  _hi_doctor_begin

  _hi_h1 "Testing scripts/doctor.sh (target)"

  _hi_h2 "Testing: doctor_target / doctor_transport_target"
  _hi_check "Resolves a running container" test_target_resolves_a_running_container
  _hi_check "...and says the ssh options on the line skip it" test_target_says_ssh_options_skip_a_container
  _hi_check "--use docker skips the probe chain" test_target_honors_a_forced_backend
  _hi_check "--use ssh wins over a running container" test_forced_ssh_overrides_a_real_container
  _hi_check "--use names the member in the forced-arm row" test_target_names_use_for_a_rowless_member
  _hi_check "A container's tag is its backend's word, a pod's its context and namespace too" test_target_names_a_backend_s_tag_files
  _hi_check "config rows: a parsing file is ok, a broken one is bad, an absent one is no row" test_config_rows_parse_the_files
  _hi_check "Falls through to ssh" test_target_falls_through_to_ssh
  _hi_check "Names the config.d file a host's tag is from" test_target_names_the_config_d_file_a_tag_is_from
  _hi_check "...and the Tag line it is from" test_target_names_the_tag_line_a_tag_is_from
  _hi_check "Container: full tier reported" test_container_target_reports_the_full_tier
  _hi_check "Container: fallback shell named" test_container_target_names_the_fallback_shell
  _hi_check "Container: silent target flagged" test_container_target_flags_a_silent_target
  _hi_check "Container with no known shell" test_container_target_flags_no_known_shell
  _hi_check "Reports the per-session wire cost" test_ssh_target_reports_the_wire_cost
  _hi_check "Holds a target's tool to its plugin's needs" test_target_holds_a_tool_to_its_plugins_needs
  _hi_check "Flags a target without base64" test_ssh_target_flags_a_missing_base64
  _hi_check "Flags a target without a tar that reads gzip" test_ssh_target_flags_a_missing_tar
  _hi_check "Flags a target without bash" test_ssh_target_flags_a_missing_bash
  _hi_check "Reports a connect failure" test_ssh_target_reports_a_connect_failure

  _hi_h2 "Testing: the install section"
  _hi_check "A wired rc file is green" test_install_section_reports_a_wired_shell
  _hi_check "...an older hi's block is named, the current one is not" test_install_section_names_an_older_hi_block
  _hi_check "An rc file naming another tree is a finding" test_install_section_flags_a_foreign_tree
  _hi_check_capable symlink "...one naming this tree by another path is not" test_install_section_knows_this_tree_by_another_path
  _hi_check "Unwired shells, absent shells, and a missing link are said" test_install_section_warns_about_an_unwired_shell_and_a_missing_link
  _hi_check "...and a shell nobody uses here is left alone" test_install_section_leaves_an_unused_shell_alone
  _hi_check_capable symlink "The link is reported, and its bindir's absence from PATH" test_install_section_reports_the_link
  _hi_check_capable symlink "A foreign link is a finding" test_install_section_flags_a_foreign_link
  _hi_check_capable symlink "hi on PATH: this tree's needs no link, another's is said" test_install_section_reads_the_hi_on_path
  _hi_check "macOS: a login bash that never reaches .bashrc is said" test_install_section_warns_about_a_darwin_login_bash
  _hi_check "...a ~/.bash_login is handed the line to add" test_install_section_hands_a_darwin_bash_login_the_line
  _hi_check "...and a ~/.bash_profile that reads .bashrc is green" test_install_section_passes_a_darwin_profile_that_reads_bashrc
  _hi_check "ZDOTDIR: lines in the file zsh never reads are said" test_install_section_warns_on_a_zdotdir_mismatch
  _hi_check "...and so are lines left under a ZDOTDIR nothing sets" test_install_section_warns_on_a_stale_zdotdir_rc
  _hi_check "A finding turns the closing line red and is the exit code" test_a_finding_turns_the_closing_line_red_and_is_the_exit_code
  _hi_check "--plain is accepted on the text report" test_plain_flag_is_accepted_on_the_text_report

  _hi_suite_end "doctor.sh (target)"
}

run_doctor_target_tests
