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

const rosterFile = "tests/lint/eval_roster"

var evalCall = regexp.MustCompile(`(?:^|[^A-Za-z0-9_-])(eval[ \t].*)`)

// evalKin is what runs text as code beside eval, and a recursive rm: each
// counted a file, by lines.
var evalKin = []struct {
	kind string
	re   *regexp.Regexp
}{
	{"source", regexp.MustCompile(`(\bsource|(^|&&|\|\||[;({])[[:space:]]*\.)[[:space:]]+"?\$`)},
	{"sh -c", regexp.MustCompile(`(^|[^A-Za-z_.])(bash|dash|zsh|fish|sh)[[:space:]]+(-[a-z]+[[:space:]]+)*-c([[:space:]]|$)`)},
	{"rm -r", regexp.MustCompile(`(^|[^A-Za-z_.])rm[[:space:]]+-[a-zA-Z]*[rR]`)},
}

// evalKinds are what a roster row may say an eval evaluates.
var evalKinds = []string{"const", "name", "own", "tool"}

// evals is every eval the payload and scripts/ hold, and each kin's count, in
// the roster's shape less an eval's <what>. Text and not syntax, since the
// files are four dialects.
func (t *tree) evals() []string {
	files := t.under("hi.sh", "load.sh", "common", "scripts")
	var rows []string
	for _, h := range code(t.grep(evalCall, files)) {
		text := evalCall.FindStringSubmatch(h.text)[1]
		rows = append(rows, "eval|"+h.file+"|"+text[:min(len(text), 72)])
	}
	for _, kin := range evalKin {
		count := map[string]int{}
		for _, h := range code(t.grep(kin.re, files)) {
			count[h.file]++
		}
		for _, file := range sortedKeys(count) {
			rows = append(rows, fmt.Sprintf("%s|%s|%d", kin.kind, file, count[file]))
		}
	}
	return rows
}

// rosterRows is the roster in evals' shape; a row with an unknown <what> keeps
// its text under "unknown", which matches nothing.
func rosterRows(lines []string) []string {
	var rows []string
	for _, line := range lines {
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		f := strings.SplitN(line, "|", 4)
		switch {
		case f[0] != "eval" && len(f) >= 3:
			rows = append(rows, strings.Join(f[:3], "|"))
		case f[0] == "eval" && len(f) == 4 && slices.Contains(evalKinds, f[2]):
			rows = append(rows, "eval|"+f[1]+"|"+f[3])
		default:
			rows = append(rows, "unknown|"+line)
		}
	}
	return rows
}

// checkEvalRoster holds the tree to tests/lint/eval_roster both ways. Text
// that runs as code is how a user's or a target's words would come to run on
// the other side, so every way in is written down.
func checkEvalRoster(t *tree, r *report) error {
	lines, err := t.lines(rosterFile)
	if err != nil {
		return err
	}
	have, want := t.evals(), rosterRows(lines)
	var bad []finding
	for _, d := range []struct {
		what     string
		rows, of []string
	}{{"not in the roster", have, want}, {"in the roster alone", want, have}} {
		for _, row := range d.rows {
			if !slices.Contains(d.of, row) {
				bad = append(bad, finding{
					verdict: found, left: d.what + ": " + row,
					label: "eval roster: " + d.what + ": " + row + " (" + rosterFile + " says what each one evaluates)",
				})
			}
		}
	}
	r.check("every eval, source, sh -c, and rm -r has its row", bad...)
	return nil
}
