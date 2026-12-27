#!/usr/bin/env bash
# The external-tool wrappers that ride along with the lint gate when their
# tool is installed, and skip yellow when it isn't: shfmt as a formatting
# gate, checkbashisms over the #!/bin/sh files, mandoc over the man page, vim
# over the editors demo's vimrc, typos over the whole tree, osv-scanner over
# the lockfiles, markdownlint and prettier over the Markdown, and tsc over
# prettier's plugin. CI always has them (setup-tools installs each from the
# mise lock, mandoc from apt; `npm ci --prefix .github` the two Markdown
# tools and `npm ci --prefix .github/typecheck` tsc), so a local skip here is
# a local-only gap, never a green run that CI would have failed.
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# The formatter as a lint: shfmt -d over the same file list shellcheck reads
# (so dist/ stays excluded). The 2-space style comes from .editorconfig, which
# shfmt picks up when invoked with no style flags. Skips yellow when shfmt is
# absent; CI pins one via .github/actions/setup-tools so the gate runs there.
#
# common/aliases.sh is left out: its sh-tier lookups are backticks, which
# shfmt rewrites to `$( )`, and fish before 3.4 refuses a `$( )` anywhere in
# a file it sources. dialects_test.sh's fish 3.3 floor is what holds it.
function lint_shfmt() {
  local f
  local -a files=()
  _hi_h2 "Checking formatting (shfmt -d, style from .editorconfig)"
  _hi_lint_has shfmt || return 0
  for f in "${_HI_SH_FILES[@]}"; do
    case "$f" in *common/aliases.sh) ;; *) files+=("$f") ;; esac
  done
  _hi_lint_cmd " | shfmt $(shfmt --version): every file already formatted" \
    " | shfmt: files need reformatting (fix with: shfmt -w on the paths below)" \
    "shfmt formatting (shfmt -w the paths it names)" shfmt -d "${files[@]}"
}

# Bashisms in the #!/bin/sh files slip past the main linter (they are valid
# bash, and not every POSIX deviation is flagged when checking as sh), and
# common/paths.sh really is sourced by dash/busybox sh on minimal targets -
# checkbashisms covers exactly that shebang list (first line only: the test
# files embed '#!/bin/sh' inside the shim scripts they generate). Skips yellow
# when absent; CI installs a pinned copy via .github/actions/setup-tools.
function lint_checkbashisms() {
  local file rel shebang bad=0
  _hi_h2 "Checking the #!/bin/sh files for bashisms (checkbashisms)"
  _hi_lint_has checkbashisms || return 0
  for file in "${_HI_SH_FILES[@]}"; do
    # `read` builtin, not `head | grep`: two forks per file over ~110 files,
    # to answer a question about one line
    IFS= read -r shebang <"$file" 2>/dev/null || shebang=""
    case "$shebang" in '#!/bin/sh'*) ;; *) continue ;; esac
    rel="${file#"$_HI_ROOT/"}"
    _hi_lint_cmd " | $rel" " | $rel" "$rel (checkbashisms)" checkbashisms "$file" || bad=$((bad + 1))
  done
  return "$bad"
}

# The man page, parsed. docs/hi.1 ships in every package and parse_test.sh
# drift-checks its flags, but until this nothing ever ran it through a roff
# parser - a macro typo renders as garbage on `man hi` and fails nothing.
# `mandoc -T lint` at warning level: a warning is a page that renders wrong
# somewhere (an unparseable .TH date, say), which is the whole point. Skips
# yellow when mandoc is absent; CI installs Ubuntu's via setup-tools.
function lint_manpage() {
  _hi_h2 "Checking the man page (mandoc -T lint)"
  _hi_lint_has mandoc || return 0
  _hi_lint_cmd " | docs/hi.1" " | docs/hi.1" "docs/hi.1 (mandoc)" mandoc -T lint -W warning "$_HI_ROOT/docs/hi.1"
}

# The editors demo's vimrc (docs/tapes/editors/vimrc), parsed by the editor
# that reads it: the demo rides it to a target under `vim -u`, so a syntax
# error in it would show on the recording.
#
# `-u <rc> -es` is the alias's own invocation, and the verdict is $v:errmsg
# written to a file, not stderr and not the exit status: vim prints the error
# to stderr in a full environment but goes silent under the `env -i` a suite
# runs in. v:errmsg is the one signal that survives either.
#
# E484 on defaults.vim is the exception, and a deliberate one: the rc sources
# it with `silent!` because a vim old enough not to ship that file would error
# on it. `silent!` suppresses the message but still sets v:errmsg, so the
# tolerated case is spelled out here.
function lint_vim_rc() {
  local err out rc="$_HI_ROOT/docs/tapes/editors/vimrc"
  _hi_h2 "Checking the editors demo's vimrc (vim -u)"
  _hi_lint_has vim || return 0
  _HI_LINT_TOTAL=$((_HI_LINT_TOTAL + 1))
  err="$_HI_WORKDIR/vim.err"
  vim -u "$rc" -es -c "call writefile([v:errmsg], '$err')" -c 'qa!' \
    </dev/null >/dev/null 2>&1 || true
  out="$(grep -v "E484.*defaults\.vim" "$err" 2>/dev/null | tr -d '[:space:]')"
  if [ -z "$out" ]; then
    _hi_align " | docs/tapes/editors/vimrc (vim)" "OK" "$GREEN"
    return 0
  fi
  _hi_lint_fail " | docs/tapes/editors/vimrc (vim)" "docs/tapes/editors/vimrc (vim)" "$(cat "$err")"
  return 1
}

# Spelling, over everything git tracks (typos honours .gitignore, so dist/ and
# the like stay out). The allowlist is .typos.toml at the root - a term it
# reads wrong goes there with a word on what it is, not into a wider ignore.
# Skips yellow when typos is absent; CI pins one via setup-tools.
function lint_typos() {
  _hi_h2 "Checking spelling (typos, allowlist in .typos.toml)"
  _hi_lint_has typos || return 0
  _hi_lint_cmd " | typos $(typos --version | awk '{print $2}'): nothing misspelt" \
    " | typos: misspellings below (a term that is right goes in .typos.toml)" \
    "spelling (typos)" typos --format brief --config .typos.toml .
}

# Known advisories in every lockfile git keeps, as Scorecard's Vulnerabilities
# check reads them after a merge, run before one. An osv-scanner.toml beside a
# lockfile (.github's) accepts the advisories it lists for that lockfile alone.
# Advisory: a finding, or a scan that could not reach api.osv.dev, prints
# yellow and never fails the gate, since SECURITY.md's scanning policy gives a
# moderate or low advisory until the next routine bump. Skips yellow when
# osv-scanner is absent; CI pins one via setup-tools.
function lint_osv() {
  local out
  _hi_h2 "Checking the lockfiles for known advisories (osv-scanner, advisory)"
  _hi_lint_has osv-scanner || return 0
  _HI_LINT_TOTAL=$((_HI_LINT_TOTAL + 1))
  if out="$(osv-scanner scan source --recursive "$_HI_ROOT" 2>&1)"; then
    _hi_align " | osv-scanner: no known advisories" "OK" "$GREEN"
    return 0
  fi
  _hi_align " | osv-scanner: advisories below (advisory, never fails the gate)" "WARN" "$YELLOW"
  printf '%s\n' "$out" | sed 's/^/      /'
  [ "${GITHUB_ACTIONS:-}" != true ] ||
    printf '%s\n' "::warning title=osv-scanner::a lockfile carries a known advisory - see the lint suites' tools output"
  return 0
}

# The Markdown git knows about - tracked, plus new files not yet added, minus
# what .gitignore drops (CLAUDE.local.md) - so a local run and CI's checkout
# read the same list. `-f`: a file deleted but not yet staged is still in the
# index. One path per line; no tracked Markdown name has a newline.
function _hi_md_files() {
  local f
  git -C "$_HI_ROOT" ls-files --cached --others --exclude-standard -- \
    '*.md' ':!:.claude/**' ':!:**/node_modules/**' | while IFS= read -r f; do
      [ -f "$_HI_ROOT/$f" ] && printf '%s\n' "$f"
    done | sort -u
}

# _hi_node_tool <name> - the path of a .github/package.json tool, or nothing
# when `npm ci --prefix .github` has not run or there is no node to run it.
function _hi_node_tool() {
  local bin="$_HI_ROOT/.github/node_modules/.bin/$1"
  [ -x "$bin" ] && command -v node >/dev/null 2>&1 && printf '%s' "$bin"
}

# _hi_lint_md_tool <tool> <heading> <ok> <failed> <note> [arg...] - one
# pinned .github/package.json tool over _HI_MD_FILES, run from the root so it
# reads its config there, with <arg>s before the file list. No version on the
# OK line: .github/package-lock.json already pins it. Skips yellow when the
# pinned copy is not installed or git listed no Markdown; `npm ci --prefix
# .github` installs it.
function _hi_lint_md_tool() {
  local tool="$1" heading="$2" ok="$3" failed="$4" note="$5"
  local bin
  shift 5
  _hi_h2 "$heading"
  bin="$(_hi_node_tool "$tool")" || {
    _hi_skip "$tool" "not installed (npm ci --prefix .github)"
    return 0
  }
  if [ "${#_HI_MD_FILES[@]}" -eq 0 ]; then
    _hi_skip "$tool" "no Markdown listed (not a git checkout?)"
    return 0
  fi
  _hi_lint_cmd " | $tool: $ok" " | $tool: $failed" "$note" "$bin" "$@" "${_HI_MD_FILES[@]}"
}

# markdownlint over the Markdown, rules from .markdownlint.yaml. Blocking: a
# heading or list slip is cheap to fix on the PR that makes it and a sweep to
# fix later.
function lint_markdownlint() {
  _hi_lint_md_tool markdownlint-cli2 \
    "Checking the Markdown (markdownlint-cli2, rules in .markdownlint.yaml)" \
    "${#_HI_MD_FILES[@]} files clean" "findings below" \
    "Markdown lint (markdownlint-cli2)"
}

# prettier --check over the same list, style from .prettierrc.yaml; files in
# .prettierignore (docs/tldr.md) are skipped even when named. The plugin
# writes each `## Contents` list from the doc's headings, so a stale list is
# a formatting failure; it is a flag, not a .prettierrc.yaml line, since that
# file is kept identical across repos.
function lint_prettier() {
  _hi_lint_md_tool prettier \
    "Checking Markdown formatting (prettier --check, style in .prettierrc.yaml)" \
    "every file already formatted" \
    "files need reformatting (fix with: prettier --write --plugin ./.github/prettier-plugin-docs.mjs on the paths below)" \
    "Markdown formatting (prettier --write --plugin ./.github/prettier-plugin-docs.mjs the paths it names)" \
    --check --plugin ./.github/prettier-plugin-docs.mjs
}

# tsc over .github/prettier-plugin-docs.mjs, by its JSDoc types and prettier's
# own declarations (.github/typecheck/tsconfig.json names the file), so a wrong
# node shape or argument there fails here and not when prettier next runs. No
# version on the OK line: .github/typecheck/package-lock.json already pins it.
# Skips yellow when the pinned copy is not installed or there is no node to
# run it; `npm ci --prefix .github/typecheck` installs it.
function lint_typecheck() {
  local bin="$_HI_ROOT/.github/typecheck/node_modules/.bin/tsc"
  _hi_h2 "Checking the prettier plugin's types (tsc, settings in .github/typecheck)"
  if [ ! -x "$bin" ] || ! command -v node >/dev/null 2>&1; then
    _hi_skip tsc "not installed (npm ci --prefix .github/typecheck)"
    return 0
  fi
  _hi_lint_cmd " | tsc: .github/prettier-plugin-docs.mjs type-checks" \
    " | tsc: type errors below" \
    "the prettier plugin's types (tsc -p .github/typecheck)" "$bin" -p .github/typecheck
}

function run_tools() {
  _hi_lint_suite_begin "Checking external-tool lints (shfmt, checkbashisms, mandoc, vim, typos, osv-scanner, markdownlint, prettier, tsc)"
  _hi_workdir toolstest

  # the same *.sh list shellcheck_test.sh builds, needed here too since shfmt
  # and checkbashisms are separate processes and cannot read its variable
  local -a _HI_SH_FILES=()
  _hi_read_lines _HI_SH_FILES < <(_hi_lint_find -name '*.sh')

  local -a _HI_MD_FILES=()
  _hi_read_lines _HI_MD_FILES < <(_hi_md_files 2>/dev/null)

  _hi_lint_halves lint_shfmt lint_checkbashisms lint_manpage lint_vim_rc lint_typos lint_osv \
    lint_markdownlint lint_prettier lint_typecheck
  _hi_lint_suite_end
}

run_tools
