#!/usr/bin/env bash
# shfmt_two_pins.sh - whether one format passes shfmt at two versions, for a
# pin that is about to move: the tracked *.sh files the newer version would
# rewrite are copied, with .editorconfig, into a scratch tree under $TMPDIR,
# rewritten there by the newer, and diffed there by the older. Nothing tracked
# is touched, and the tree stays for reading: outside the checkout, where the
# lint group's sweep of *.sh would read its copies. Both versions come from
# mise.
#
#   bash tests/scratch/shfmt_two_pins.sh 3.14.1 3.15.0
#
# Output goes to the terminal and to local/shfmt_two_pins.log, which ends with
# the line "handed: exit N": 0 when the older accepts the newer's format, 1
# when it does not, with its diff above.
set -uo pipefail

old="${1:?the older shfmt version}"
new="${2:?the newer shfmt version}"
root="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$root" || exit 2
log="$root/local/shfmt_two_pins.log"
mkdir -p local
: >"$log"

function main() {
  local tree f rc=0
  local -a paths=()
  tree="$(mktemp -d "${TMPDIR:-/tmp}/hi.shfmt_two_pins.XXXXXX")" || return 2
  cp .editorconfig "$tree/" || return 2
  # every tracked *.sh but common/aliases.sh, which the lint group keeps from
  # shfmt
  while IFS= read -r f; do
    case "$f" in */*) mkdir -p "$tree/${f%/*}" ;; esac
    cp "$f" "$tree/$f" || return 2
    paths+=("$tree/$f")
  done < <(git ls-files -z -- '*.sh' ':!:common/aliases.sh' | xargs -0 mise x "shfmt@$new" -- shfmt -l)
  printf 'shfmt %s rewrites %s tracked files\n' "$new" "${#paths[@]}"
  [ "${#paths[@]}" -gt 0 ] || return 0
  printf '%s\n' "${paths[@]#"$tree"/}"
  mise x "shfmt@$new" -- shfmt -w "${paths[@]}" || return 2
  mise x "shfmt@$old" -- shfmt -d "${paths[@]}" || rc=1
  if [ "$rc" -eq 0 ]; then
    printf 'shfmt %s accepts that format: one reformat passes both pins\n' "$old"
  else
    printf 'shfmt %s rewrites it back, as above: no format passes both pins\n' "$old"
  fi
  printf 'the rewritten copies are under %s\n' "$tree"
  return "$rc"
}

main 2>&1 | tee -a "$log"
rc="${PIPESTATUS[0]}"
printf '\nhanded: exit %s\n' "$rc" >>"$log"
exit "$rc"
