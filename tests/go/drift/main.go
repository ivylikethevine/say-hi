// Command drift holds what the tree writes down in two places to agreeing: a
// spelling floor, a pin and its copies, docs/GLOSSARY.md's tags,
// docs/SETTINGS.md's rows, and that every failing test case says why. Each
// check reads files of the tree and runs nothing of it.
//
//	drift <root> tree|docs
//
// It prints records (report.go) that tests/lib/lint.sh's _hi_lint_drift
// renders, and exits 0 whatever it found: a finding is a record. An exit of 1
// is a check that could not run, 2 a usage error.
package main

import (
	"bufio"
	"fmt"
	"os"
)

const (
	// none is the length of an empty list.
	none = 0
	// one is a count of one: a list of one, a step on, a line number's base.
	one = 1
	// first is a list's first index.
	first = 0
	// group and secondGroup are a match's first two groups.
	group       = 1
	secondGroup = 2
	// every is regexp's count for all the matches.
	every = -1
	// rootArg and partArg are the command line's words, of argc.
	rootArg = 1
	partArg = 2
	argc    = 3
	// exitRun is a check that could not run, exitUsage a usage error.
	exitRun   = 1
	exitUsage = 2
)

// A check is one heading and the rows under it.
type check struct {
	head string
	run  func(*tree, *report) error
}

// parts are the two suites the checks are dealt into, in run order.
func parts() map[string][]check {
	return map[string][]check{
		"tree": {
			{"Checking for bash-4-only constructs (macOS ships bash 3.2)", checkBash32},
			{"Checking for one-userland spellings (docs/SYNTAX.md)", checkPortable},
			{"Checking the paired spellings (docs/SYNTAX.md)", checkPortablePairs},
			{"Checking for a $HOME default for the say-hi tree", checkHomeDefault},
			{"Checking no shipped file is gitignored", checkIgnoredPayload},
			{
				"Checking the docker-compatible family across its two files",
				checkContainerFamily,
			},
			{
				"Checking the runtime-directory copy (common/core.sh, common/targets.sh)",
				checkRuntimeDir,
			},
			{"Checking every eval and its kin against tests/lint/eval_roster", checkEvalRoster},
			{"Checking tests/dockerfiles/ against its callers", checkDockerfiles},
			{"Checking image tags against the tests/dockerfiles pins", checkImageTags},
			{"Checking that every pinned image:tag agrees on one digest", checkImageDigests},
			{"Checking that every failing arm of a case says why", checkCaseReasons},
			{
				"Checking that every helper a case negates or reports through exists",
				checkCaseSubjects,
			},
			{"Checking mise.toml against the pins it copies", checkMise},
		},
		"docs": {
			{"Checking GLOSSARY tags against docs/GLOSSARY.md", checkGlossaryTags},
			{"Checking scripts/settings against docs/SETTINGS.md and the tree", checkSettingsTable},
			{"Checking common/core.sh's defaults block", checkSettingDefaults},
			{"Checking scripts/settings' <check> column", checkSettingChecks},
			{"Checking docs for Liquid syntax outside {% raw %}", checkLiquid},
			{"Checking site pages' relative links against Jekyll's exclusions", checkSiteLinks},
			{"Checking docs/tldr.md against common/flags", checkTldr},
		},
	}
}

func main() {
	var checks []check
	if len(os.Args) == argc {
		checks = parts()[os.Args[partArg]]
	}

	if checks == nil {
		_, _ = fmt.Fprintln(os.Stderr, "usage: drift <root> tree|docs")

		os.Exit(exitUsage)
	}

	err := run(os.Args[rootArg], checks)
	if err != nil {
		_, _ = fmt.Fprintln(os.Stderr, "drift:", err)

		os.Exit(exitRun)
	}
}

func run(root string, checks []check) error {
	checkout, err := openTree(root)
	if err != nil {
		return err
	}

	out := bufio.NewWriter(os.Stdout)
	rep := newReport(out)

	for _, each := range checks {
		rep.head(each.head)

		err = each.run(checkout, rep)
		if err != nil {
			return fmt.Errorf("%s: %w", each.head, err)
		}
	}

	rep.end()

	if rep.err != nil {
		return fmt.Errorf("writing the records: %w", rep.err)
	}

	err = out.Flush()
	if err != nil {
		return fmt.Errorf("writing the records: %w", err)
	}

	return nil
}
