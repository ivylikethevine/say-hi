#!/usr/bin/env bash
# The repo-consistency sweeps over the docs: GLOSSARY's tags, SETTINGS.md's
# table, the Liquid rule, the site's links, and the tldr page. drift_test.sh's
# other half, a suite of its own; the checks are tests/go/drift's docs.go and
# settings.go.
set -euo pipefail

# shellcheck source=../test_lib.sh
source "${_HI_TEST_LIB:-${BASH_SOURCE[0]%/*}/../test_lib.sh}"

function lint_drift_docs() { _hi_lint_drift docs; }

function run_drift_docs() {
  _hi_lint_suite_begin "Checking repo-consistency drift (docs)"
  _hi_workdir driftdocstest
  _hi_lint_halves lint_drift_docs
  _hi_lint_suite_end
}

run_drift_docs
