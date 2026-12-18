#!/usr/bin/env bash
# alpine_runner.sh - the runner's own suite (test_runner) on the Alpine client
# CI's `fast suites (Alpine client)` job builds: busybox userland, no perl,
# python3 for the pty cases. Same image and user as that job, this checkout
# copied in read-only, so its uncommitted changes are what runs.
#
#   bash tests/scratch/alpine_runner.sh
#
# Output goes to the terminal and to local/alpine_runner.log, which ends with
# the line "handed: exit N": the runner's exit, 0 when the suite passed.
set -uo pipefail

root="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$root" || exit 2
log="$root/local/alpine_runner.log"
mkdir -p local
: >"$log"

function main() {
  docker build -q -t hi-alpine-client \
    --build-arg PKGS="bash zsh fish git python3 openssh-client openssl" \
    -f tests/dockerfiles/alpine-shell.Dockerfile tests/dockerfiles || return 2
  docker run --rm -v "$root:/src:ro" hi-alpine-client sh -euc '
    adduser -D hi
    mkdir -p /home/hi/hi-tree
    cp -a /src /home/hi/hi-tree/say-hi
    chown -R hi:hi /home/hi/hi-tree
    su -s /bin/sh hi -c "cd /home/hi/hi-tree/say-hi &&
      git config --global --add safe.directory \"\$PWD\" &&
      _HI_HOME=/home/hi/hi-tree _HI_RUN_DEADLINE=420 bash tests/test_runner.sh test_runner"'
}

main 2>&1 | tee -a "$log"
rc="${PIPESTATUS[0]}"
printf '\nhanded: exit %s\n' "$rc" >>"$log"
exit "$rc"
