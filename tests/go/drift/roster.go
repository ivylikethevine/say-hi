package main

import (
	"cmp"
	"fmt"
	"maps"
	"regexp"
	"slices"
	"strings"
)

func sortedKeys[K cmp.Ordered, V any](m map[K]V) []K { return slices.Sorted(maps.Keys(m)) }

const (
	rosterFile = "tests/lint/eval_roster"
	// bar parts a roster row's fields: <kind>|<file>|<what>|<text> for an
	// eval, <kind>|<file>|<count> for its kin.
	bar      = "|"
	evalKind = "eval"
	// rosterFields is an eval row's fields, kinFields a kin row's.
	rosterFields = 4
	kinFields    = 3
	// rowKind, rowFile, rowWhat and rowText are a row's fields.
	rowKind = 0
	rowFile = 1
	rowWhat = 2
	rowText = 3
	// evalQuote is how much of an eval's line its row quotes.
	evalQuote = 72
)

var evalCall = regexp.MustCompile(`(?:^|[^A-Za-z0-9_-])(eval[ \t].*)`)

// A kin is what runs text as code beside eval, or a recursive rm: each
// counted a file, by lines.
type kin struct {
	kind string
	re   *regexp.Regexp
}

func evalKins() []kin {
	return []kin{
		{"source", regexp.MustCompile(`(\bsource|(^|&&|\|\||[;({])\s*\.)\s+"?\$`)},
		{"sh -c", regexp.MustCompile(`(^|[^A-Za-z_.])(bash|dash|zsh|fish|sh)[[:space:]]+` +
			`(-[a-z]+[[:space:]]+)*-c([[:space:]]|$)`)},
		{"rm -r", regexp.MustCompile(`(^|[^A-Za-z_.])rm\s+-[a-zA-Z]*[rR]`)},
	}
}

// evalWhats are what a roster row may say an eval evaluates.
func evalWhats() []string { return []string{"const", "name", "own", "tool"} }

// evals is every eval the payload and scripts/ hold, and each kin's count, in
// the roster's shape less an eval's <what>. Text and not syntax, since the
// files are four dialects.
func (t *tree) evals() []string {
	files := t.under("hi.sh", "load.sh", "common", "scripts")
	hits := code(t.grep(evalCall, files))

	rows := make([]string, none, len(hits))
	for _, h := range hits {
		text := evalCall.FindStringSubmatch(h.text)[group]
		rows = append(rows, evalKind+bar+h.file+bar+text[:min(len(text), evalQuote)])
	}

	for _, each := range evalKins() {
		rows = append(rows, kinRows(each, code(t.grep(each.re, files)))...)
	}

	return rows
}

// kinRows is a kin's count in each file, in the files' order.
func kinRows(each kin, hits []hit) []string {
	count := map[string]int{}
	for _, h := range hits {
		count[h.file]++
	}

	rows := make([]string, none, len(count))
	for _, file := range sortedKeys(count) {
		rows = append(rows, fmt.Sprintf("%s|%s|%d", each.kind, file, count[file]))
	}

	return rows
}

// rosterRows is the roster in evals' shape.
func rosterRows(lines []string) []string {
	var rows []string

	for _, line := range lines {
		if line != "" && !strings.HasPrefix(line, "#") {
			rows = append(rows, rosterRow(line))
		}
	}

	return rows
}

// rosterRow is one line of the roster in evals' shape; a row with an unknown
// <what> keeps its text under "unknown", which matches nothing.
func rosterRow(line string) string {
	fields := strings.SplitN(line, bar, rosterFields)
	isEval := fields[rowKind] == evalKind

	switch {
	case !isEval && len(fields) >= kinFields:
		return strings.Join(fields[:kinFields], bar)
	case isEval && len(fields) == rosterFields && slices.Contains(evalWhats(), fields[rowWhat]):
		return evalKind + bar + fields[rowFile] + bar + fields[rowText]
	default:
		return "unknown" + bar + line
	}
}

// checkEvalRoster holds the tree to tests/lint/eval_roster both ways. Text
// that runs as code is how a user's or a target's words would come to run on
// the other side, so every way in is written down.
func checkEvalRoster(src *tree, rep *report) error {
	lines, err := src.lines(rosterFile)
	if err != nil {
		return err
	}

	have, want := src.evals(), rosterRows(lines)
	bad := unmatched("not in the roster", have, want)
	bad = append(bad, unmatched("in the roster alone", want, have)...)
	rep.check("every eval, source, sh -c, and rm -r has its row", bad...)

	return nil
}

// unmatched is a finding for each of rows that is none of others.
func unmatched(what string, rows, others []string) []finding {
	var bad []finding

	for _, row := range rows {
		if !slices.Contains(others, row) {
			bad = append(bad, sighting(what+": "+row,
				"eval roster: "+what+": "+row+" ("+rosterFile+" says what each one evaluates)"))
		}
	}

	return bad
}
