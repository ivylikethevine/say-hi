#!/usr/bin/env bash
# Drives hi.sh's real docker path - see tests/lib/backend.sh's
# _hi_container_backend_test for what this actually does and why it's shared
# with podman_test.sh. docker also gets one extra case podman does not:
# compose service aliases, docker-only per hi.sh's _hi_compose_container.
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# _hi_docker_case <label> <what> <want> <target> <cmd> [run arg...] - <cmd>
# through hi at <target> ("-": the case's own container), on a debian
# container started with those run args and removed after
function _hi_docker_case() {
  local label="$1" what="$2" want="$3" target="$4" cmd="$5" rc=1 _HI_CONTAINER=""
  shift 5
  if _hi_start_case_container "$label" debian:bookworm-slim "$@"; then
    [ "$target" != - ] || target="$_HI_CONTAINER"
    _hi_exec_case "$label" "docker path ($what)" "$want" 30 "$target" "$cmd" && rc=0
  fi
  _hi_rm_container "$_HI_CONTAINER"
  return "$rc"
}

# A container carrying a compose label, driven through the *alias* rather than
# $_HI_CONTAINER - the point is proving _hi_compose_container resolves it, not
# that the real name still works (the plain "bash" case covers that path).
function _hi_docker_compose_alias_case() {
  local alias="hi-dockertest-composesvc-$$"
  _hi_cecho " | Alias: $alias"
  _hi_docker_case compose "compose alias" "$_HI_TEST_MARKER" "$alias" "$(_hi_probe_cmd "$_HI_TEST_MARKER" bash)" \
    --label "com.docker.compose.service=$alias"
}

# A read-only root with $TMPDIR pointing at the one writable mount - the shape
# a pod with readOnlyRootFilesystem and an emptyDir gets - has to land the
# tree under $TMPDIR (the marker asserts $_HI_ROOT's parent), and the same
# container with nowhere writable at all has to say so and name --plain rather
# than fail at the copy with a message about the copy. Docker-only for the
# same reason as the compose case: podman's flags for both differ, and the
# code under test (the target-side mkdir) is one function across backends.
function _hi_docker_case_tmpdir() {
  _hi_docker_case tmpdir "read-only root, \$TMPDIR" "$_HI_TEST_MARKER" - \
    "$(_hi_probe_cmd "$_HI_TEST_MARKER" rooted_under /scratch)" --read-only --tmpfs /scratch -e TMPDIR=/scratch
}

function _hi_docker_case_notmp() {
  _hi_docker_case notmp "nowhere writable" "no writable temp directory" - "echo $_HI_TEST_MARKER" --read-only
}

_hi_container_backend_test docker _hi_docker_compose_alias_case _hi_docker_case_tmpdir _hi_docker_case_notmp
