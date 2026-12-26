#!/usr/bin/env bash
# hi's ssh path on the oldest release of each distribution still in support
# (docs/COMPAT-MATRIX-V1.md): Rocky Linux 8 for RHEL 8, whose zsh 5.5.1 is
# hi's zsh floor; Ubuntu 22.04, whose fish 3.3.1 is its fish floor; and
# openSUSE Leap 16.0. Each image is an sshd target of the debian one's
# contract (tests/lib/ssh.sh), so the ssh suite's case runners drive it: a
# command under every login shell the image has, and an interactive session,
# the only shape that reaches load(), under each shell hi styles there, its
# tree gone afterwards and no shell error in either transcript.
#
# GLOSSARY: HI.30 + HI.34
# shellcheck disable=SC2329
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

_HI_SSH_CASE_PREFIX=hi-oldest

# RHEL 8's OpenSSH 8.0 has neither sntrup761 nor mlkem768, so a client whose
# own ssh config narrows the key exchange to those two cannot negotiate with
# it. That is ssh's to settle, not hi's: the suite's ssh offers curve25519 as
# well, whatever the developer's config says.
_HI_SSH_OPTS+=(-o KexAlgorithms=+curve25519-sha256)

# <image>|<login shell of each command case>|<login shell of each interactive
# case>, a shell a <label>:<path> word
_HI_OLDEST=(
  "rocky8|bash:/bin/bash zsh:/bin/zsh|bash:/bin/bash zsh:/bin/zsh"
  "ubuntu2204|bash:/bin/bash dash:/bin/dash zsh:/usr/bin/zsh fish:/usr/bin/fish|bash:/bin/bash zsh:/usr/bin/zsh fish:/usr/bin/fish"
  "leap160|bash:/bin/bash zsh:/usr/bin/zsh fish:/usr/bin/fish|bash:/bin/bash zsh:/usr/bin/zsh fish:/usr/bin/fish"
)

# _hi_oldest_image <image> <dockerfile> - <image>'s build, backgrounded under
# its name: the entrypoint moves hitest's login shell as the debian image's
# does
function _hi_oldest_image() {
  # shellcheck disable=SC2016 # entrypoint.sh content, resolved on the container
  _hi_sshd_entrypoint "$_HI_WORKDIR/$1" /bin/bash 'usermod -s "${LOGIN_SHELL:-/bin/bash}" hitest'
  _hi_bg "$1" _hi_build_image "$1" "$_HI_SSH_CASE_PREFIX-$1-$$" "the $1 cases" -f "$2" "$_HI_WORKDIR/$1"
}

function run_ssh_oldest_tests() {
  local row image cmds live pair ok
  _hi_require_backend docker

  _hi_workdir oldest
  _hi_h1 "Testing hi's ssh path on the oldest releases in support"
  _hi_ssh_keypair
  _HI_TEST_MARKER="HI_OLDEST_OK"

  _hi_h2 "Building test images"
  _hi_oldest_image rocky8 "$(_hi_dockerfile sshd-rocky8)"
  _hi_oldest_image ubuntu2204 "$(_hi_dockerfile sshd-ubuntu2204)"
  _hi_oldest_image leap160 "$(_hi_dockerfile sshd-leap160)"
  wait

  _hi_pty_stdin auto
  _hi_suite_begin
  _hi_par_begin "oldest-release cases"
  for row in "${_HI_OLDEST[@]}"; do
    IFS='|' read -r image cmds live <<<"$row"
    _hi_bg_ok "$image" ok
    for pair in $cmds; do
      if [ "$ok" = 1 ]; then
        _hi_par_case "$image-${pair%%:*}" _hi_ssh_run_case "$image-${pair%%:*}" "$_HI_SSH_CASE_PREFIX-$image-$$" \
          "${pair#*:}" "$(_hi_probe_cmd "$_HI_TEST_MARKER" bash)"
      else
        _hi_skip "[$image-${pair%%:*}]" "image did not build"
      fi
    done
    for pair in $live; do
      if [ "$ok" = 1 ]; then
        _hi_par_case "$image-${pair%%:*}-interactive" _hi_run_interactive_case "$image-${pair%%:*}-interactive" \
          "$_HI_SSH_CASE_PREFIX-$image-$$" "${pair#*:}" '! ls -d /tmp/*.hi.* >/dev/null 2>&1'
      else
        _hi_skip "[$image-${pair%%:*}-interactive]" "image did not build"
      fi
    done
  done
  _hi_par_wait

  # a shell older than hi expects mostly does not break the session: it prints
  # its error and carries on, so every transcript has to be clean as well.
  # Files the cases wrote, read after the batch; a case that left none has
  # failed above, and has nothing to read.
  local out
  for row in "${_HI_OLDEST[@]}"; do
    IFS='|' read -r image cmds live <<<"$row"
    _hi_built "$image" || continue
    for pair in $cmds; do
      out="$_HI_WORKDIR/$image-${pair%%:*}.ssh.out"
      [ ! -f "$out" ] || _hi_case _hi_transcript_is_clean "$image-${pair%%:*}" "$out"
    done
    for pair in $live; do
      out="$_HI_WORKDIR/$image-${pair%%:*}-interactive.interactive.out"
      [ ! -f "$out" ] || _hi_case _hi_transcript_is_clean "$image-${pair%%:*}-interactive" "$out"
    done
  done

  _hi_suite_end "" \
    "hi's ssh path held on the oldest releases in support ($_HI_TOTAL cases)" \
    "hi's ssh path FAILED on an oldest release in support: $_HI_FAILED/$_HI_TOTAL cases"
}

run_ssh_oldest_tests
