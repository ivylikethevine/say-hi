#!/usr/bin/env bash
# The repo-consistency sweeps: that something written down elsewhere (a bash-4
# floor, a retired default, docs/GLOSSARY.md, docs/SETTINGS.md, an image pin)
# still agrees with the tree. They are Go, in tests/go/drift, so what reads
# bash reads it with a bash parser; this suite holds that program to gofmt,
# go vet, its own tests and golangci-lint, and prints what it finds.
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

# golangci-lint from the module's folder, which is where it reads go.mod;
# every linter and formatter .golangci.yml leaves on.
function _hi_golangci() {
  (cd tests/go && GOTOOLCHAIN=local golangci-lint run --config ../../.golangci.yml ./...)
}

function lint_go() {
  local bad=0
  _hi_h2 "Checking the program itself (tests/go)"
  _hi_lint_has go || return 0
  _hi_lint_has gofmt || return 0
  _hi_lint_cmd " | gofmt: tests/go is formatted" " | gofmt -d tests/go" "gofmt: gofmt -w tests/go" \
    gofmt -d tests/go || bad=$((bad + 1))
  _hi_lint_cmd " | go vet" " | go vet" "go vet: tests/go" env GOTOOLCHAIN=local go -C tests/go vet ./... || bad=$((bad + 1))
  _hi_lint_cmd " | go test" " | go test" "go test: tests/go" env GOTOOLCHAIN=local go -C tests/go test ./... || bad=$((bad + 1))
  # skips yellow without the tool; CI pins one via setup-tools
  _hi_lint_has golangci-lint || return "$bad"
  _hi_lint_cmd " | golangci-lint $(golangci-lint version --short 2>/dev/null): no finding" \
    " | golangci-lint: findings below (settings in .golangci.yml)" \
    "golangci-lint: tests/go" _hi_golangci || bad=$((bad + 1))
  return "$bad"
}

function lint_drift() { _hi_lint_drift tree; }

function run_drift() {
  _hi_lint_suite_begin "Checking repo-consistency drift"
  _hi_workdir drifttest
  _hi_lint_halves lint_go lint_drift
  _hi_lint_suite_end
}

run_drift
