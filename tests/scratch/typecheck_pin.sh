#!/usr/bin/env bash
# typecheck_pin.sh - pins, or moves the pins of, the type checker the lint
# group runs over .github/prettier-plugin-docs.mjs, then runs it once:
#
#   1. writes typescript and @types/node (CI's node major) into
#      .github/typecheck/package.json at exact versions, the newest released
#      at least seven days ago, and their lock beside it;
#   2. installs them from that lock, as CI does;
#   3. runs tsc over the plugin;
#   4. runs prettier --check with the plugin over the tracked Markdown, so a
#      change to the plugin that altered what it writes shows here.
#
#   bash tests/scratch/typecheck_pin.sh
#
# It reaches registry.npmjs.org, and writes .github/typecheck/package.json,
# its package-lock.json and its node_modules, nothing else in the tree. Output
# goes to the terminal and to local/typecheck_pin.log, which starts with
# "handed: start ID" (ID is its first argument, or the start time) and ends
# with "handed: exit N": the first failed step's status, or 0.
set -uo pipefail

root="$(cd "${BASH_SOURCE[0]%/*}/../.." && pwd)"
cd "$root" || exit 2
log="$root/local/typecheck_pin.log"
mkdir -p local
printf 'handed: start %s\n' "${1:-$(date +%s)}" >"$log"

# ci.yml's node-version, which @types/node follows
node_major=24
dir=.github/typecheck

function main() {
  local before
  before="$(date -u -d '7 days ago' +%Y-%m-%dT%H:%M:%SZ)" || return 2
  printf '== pin (released before %s)\n' "$before"
  npm install --prefix "$dir" --save-dev --save-exact --package-lock-only \
    --ignore-scripts --no-audit --no-fund --before "$before" \
    typescript "@types/node@$node_major" || return
  printf '== install\n'
  npm ci --prefix "$dir" --ignore-scripts --no-audit --no-fund || return
  printf '== tsc %s\n' "$("$dir/node_modules/.bin/tsc" --version)"
  "$dir/node_modules/.bin/tsc" -p "$dir" || return
  printf '== prettier --check with the plugin\n'
  git ls-files -z -- '*.md' ':!:.claude/**' |
    xargs -0 .github/node_modules/.bin/prettier --check \
      --plugin ./.github/prettier-plugin-docs.mjs || return
  printf '== done\n'
}

main 2>&1 | tee -a "$log"
rc="${PIPESTATUS[0]}"
printf '\nhanded: exit %s\n' "$rc" >>"$log"
exit "$rc"
