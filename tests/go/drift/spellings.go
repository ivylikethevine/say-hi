package main

import (
	"path"
	"regexp"
	"slices"
	"strings"
)

// shellExt names a shell file.
const shellExt = ".sh"

// A spelling is a construct the tree does without, and what it is or what to
// write instead. These match text, not syntax: a probe handed to a target's
// shell in quotes has to run there too.
type spelling struct {
	pattern string
	what    string
}

// bash32 is what macOS's bash 3.2 lacks. shellcheck can't help: each is valid
// bash, just not valid old bash, and most fail at run time and not at parse
// time (tests/targets/ssh_test.sh's bash32 cases hold the same rule against a
// real 3.2).
//
// The last two are no version issue. ${!a[@]+...} is a trap both ways: bash
// 3.2 expands it to nothing whatever the array holds, and bash 5 reads an
// indirect reference and dies; a plain "${!a[@]}" is already empty-safe. And
// bash 3.2 reads the pattern of a ${x//pat/rep} up to the first /, one inside
// a nested expansion included.
//
// One trap no pattern can catch: bash 3.2's $( ... ) scanner does not skip
// comments, so an apostrophe or an unbalanced paren in a comment inside a
// command substitution opens a quote that swallows the rest of the file. Keep
// those comments free of both; `bash -n` under the bash:3.2 image sees it.
func bash32() []spelling {
	return []spelling{
		{`\bmapfile\b|\breadarray\b`, "mapfile/readarray (bash 4) - use _hi_read_lines"},
		{`\b(declare|local|typeset)[[:space:]]+-[a-zA-Z]*A\b`, "associative arrays (bash 4)"},
		{`\b(declare|local|typeset)[[:space:]]+-[a-zA-Z]*n\b`, "namerefs (bash 4.3)"},
		{`\$\{[A-Za-z_][A-Za-z_0-9]*(\[[^]]*\])?(,,?|\^\^?)\}`, "case conversion (bash 4)"},
		{`\bwait[[:space:]]+-n\b`, "wait -n (bash 4.3)"},
		{`\$\{![A-Za-z_][A-Za-z_0-9]*\[[@*]\][+:-]`, `${!a[@]+...} - use a plain "${!a[@]}"`},
		{
			`\$\{[A-Za-z_][A-Za-z_0-9]*//?[^}]*\$\{[A-Za-z_][A-Za-z_0-9]*(%%?|##?)[^}]*/`,
			"a / in an expansion nested in ${x//...} - bash 3.2 ends the pattern there; " +
				"cut it into a variable first",
		},
	}
}

// portable is the enforced rows of docs/SYNTAX.md, which says what to write
// instead and which target each one broke. A spelling that needs a judgement
// call (sed's `\|`) is a row there without a pattern here.
func portable() []spelling {
	return []spelling{
		{`\becho[[:space:]]+-e\b`, "echo -e - dash and a POSIX-mode sh print the -e; use printf"},
		{`\bdate\b[^#]*%-[a-zA-Z]`, "date %-X (GNU) - BSD prints it literally; use %e (HI.10)"},
		{
			`\bsed[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*r\b`,
			"sed -r (GNU) - use sed -E",
		},
		{
			`\bsed[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*i\b`,
			"sed -i - its flag differs BSD/GNU (HI.08)",
		},
		{
			`\bgrep[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*P`,
			"grep -P - BSD and busybox grep have no PCRE; use -E",
		},
		{
			`\breadlink[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*f\b`,
			"readlink -f - absent from older macOS; cd -P then pwd -P",
		},
		{
			`\bxargs[[:space:]]+(-[a-zA-Z0-9]+[[:space:]]+)*-[a-zA-Z0-9]*r\b`,
			"xargs -r (GNU) - guard the empty input instead",
		},
		{`\bhead[[:space:]]+-n[[:space:]]*-[0-9]`, "head -n -N (GNU) - use sed to drop the tail"},
		{
			`\bsed[[:space:]]+(-[a-zA-DF-Z]+[[:space:]]+)*(-e[[:space:]]+)?'[^']*\\\|`,
			"sed backslash-bar alternation (GNU) - use sed -E",
		},
		{
			`\bgrep[[:space:]]+(-[a-zA-DF-Z]+[[:space:]]+)*(-e[[:space:]]+)?'[^']*\\\|`,
			"grep backslash-bar alternation (GNU) - use grep -E, or an -e each",
		},
		{
			`\bprintf[[:space:]]+-v[[:space:]]+[^[:space:]]+[[:space:]]+(''|"")` +
				`([[:space:];)]|$)`,
			"printf -v x '' - bash 3.2 skips it; printf -v x '%s' '' (HI.05)",
		},
		{
			`\b(gensub|strftime|systime|asorti?|patsplit)[[:space:]]*\(`,
			"a gawk-only awk function - mawk, busybox, and BSD awk have none",
		},
		{
			`\bmktemp\b[^;|]*-t[[:space:]]+[A-Za-z0-9._/-]*[A-WYZa-z0-9._/-]` +
				`([[:space:])"']|$)`,
			"mktemp -t with no X template - GNU refuses it",
		},
	}
}

// homeDefault is the retired ~/say-hi default, in both dialects that spelled
// it. A wrong guess does not fail, it reads another tree (GLOSSARY, HI.33).
func homeDefault() []spelling {
	return []spelling{
		{
			`\$\{_HI_HOME:[-=]\$\{?HOME\}?\}`,
			"${_HI_HOME:-$HOME} tree default - derive it from the file's own path",
		},
		{`set -g?x? *_HI_HOME +(~|\$HOME)([^A-Za-z_]|$)`, "fish `set -gx _HI_HOME ~` tree default"},
	}
}

// bash32Exempt: scan_pinned_images.sh runs on an ubuntu runner alone, and its
// worker pool needs bash 4.3's `wait -n`; its header says so.
func bash32Exempt() []string { return []string{"scan_pinned_images.sh"} }

// portableExempt: both edit files only inside a Linux container, where sed is
// GNU's: the p10k fixture's ~/.zshrc and repo_test.sh's Fedora mirror pin.
func portableExempt() []string { return []string{"p10k.sh", "repo_test.sh"} }

func checkBash32(src *tree, rep *report) error {
	checkSpellings(src, rep, "bash-4 construct", bash32(),
		exempt(src.swept(shellExt), bash32Exempt()))

	return nil
}

func checkPortable(src *tree, rep *report) error {
	checkSpellings(src, rep, "one-userland spelling", portable(),
		exempt(src.swept(shellExt), portableExempt()))

	return nil
}

// checkHomeDefault reads the zsh and fish files, which most want the default,
// and the docs, since one teaching it is what a packager reads.
func checkHomeDefault(src *tree, rep *report) error {
	checkSpellings(src, rep, "tree default", homeDefault(),
		src.swept(shellExt, ".zsh", ".fish", markdown))

	return nil
}

func exempt(files, names []string) []string {
	return slices.DeleteFunc(files, func(rel string) bool {
		return slices.Contains(names, path.Base(rel))
	})
}

// checkSpellings is one check a row, over every line that is no comment.
func checkSpellings(src *tree, rep *report, kind string, rows []spelling, files []string) {
	for _, row := range rows {
		rep.check("no "+row.what, sightings(row.what, kind+labelSep+row.what,
			code(src.grep(regexp.MustCompile(row.pattern), files)))...)
	}
}

// sightings is one finding over every hit, or none.
func sightings(left, label string, hits []hit) []finding {
	if len(hits) == none {
		return nil
	}

	return []finding{{verdict: found, left: left, label: label, text: hitLines(hits)}}
}

var (
	statGNU   = regexp.MustCompile(`\bstat\s+-c\b`)
	statBSD   = regexp.MustCompile(`\bstat\s+-f\b`)
	pipefail  = regexp.MustCompile(`set -(euo|o) pipefail`)
	strictOn  = regexp.MustCompile(`^set -euo pipefail`)
	strictOff = regexp.MustCompile(`^\s*(set \+euo pipefail|_hi_opts_restore )`)
	// `||` before the grep is an alternative, not a pipe.
	pipeGrepQ = regexp.MustCompile(`[^|]\|[[:space:]]*grep[[:space:]]+(-[A-Za-z]+[[:space:]]+)*` +
		`-[A-Za-z]*q[A-Za-z]*([[:space:]]|$)`)
)

// sourced is a file an interactive shell sources.
func sourced(rel string) bool {
	return rel == hiScript || rel == "load.sh" ||
		path.Dir(rel) == "common" && path.Ext(rel) == shellExt
}

// strictAtEnd is whether lines leave strict mode on.
func strictAtEnd(lines []string) bool {
	strict := false

	for _, line := range lines {
		if strictOn.MatchString(line) {
			strict = true
		}

		if strictOff.MatchString(line) {
			strict = false
		}
	}

	return strict
}

// strictLeftOn is every sourced file that leaves strict mode on.
func (t *tree) strictLeftOn() ([]string, error) {
	var left []string

	for _, rel := range t.files {
		if !sourced(rel) {
			continue
		}

		lines, err := t.lines(rel)
		if err != nil {
			return nil, err
		}

		if strictAtEnd(lines) {
			left = append(left, rel)
		}
	}

	return left, nil
}

// checkPortablePairs is docs/SYNTAX.md's three rows one pattern cannot see.
func checkPortablePairs(src *tree, rep *report) error {
	scripts := src.source(hasExt(shellExt))

	// GNU's `stat -c` is fine beside its BSD twin on the same line, and nowhere
	// else
	alone := slices.DeleteFunc(code(src.grep(statGNU, scripts)), func(h hit) bool {
		return statBSD.MatchString(h.text)
	})
	rep.check("no stat -c without its stat -f twin", sightings(
		"stat -c without its stat -f twin (BSD and macOS stat)",
		"one-userland spelling: stat -c without stat -f", alone)...)

	// a file an interactive shell sources turns strict mode off again, or the
	// user's shell dies on its next non-zero status (GLOSSARY, HI.15)
	left, err := src.strictLeftOn()
	if err != nil {
		return err
	}

	var strict []finding

	if len(left) > none {
		joined := strings.Join(left, " ")
		strict = append(strict, sighting("strict mode left on in a sourced file: "+joined,
			"strict mode left on (HI.15): "+joined))
	}

	rep.check("every sourced file turns strict mode off again", strict...)

	// under pipefail grep's early exit SIGPIPEs the writer, and the pipeline
	// reads 141
	piped := slices.DeleteFunc(slices.Clone(scripts), func(rel string) bool {
		return len(src.grep(pipefail, []string{rel})) == none
	})
	rep.check("no pipe into grep -q under pipefail", sightings(
		"a pipe into grep -q under pipefail (SIGPIPE on OpenBSD)",
		"one-userland spelling: a pipe into grep -q under pipefail",
		code(src.grep(pipeGrepQ, piped)))...)

	return nil
}
