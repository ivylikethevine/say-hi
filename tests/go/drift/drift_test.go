package main

import (
	"bytes"
	"maps"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"testing"
)

const (
	// slipFields are a slip's fields a scan's row keeps, slipKind its kind's.
	slipFields = 3
	slipKind   = 2
	// recordLabel is a fail record's label field.
	recordLabel = 2
	// dirMode and fileMode are a planted tree's.
	dirMode  = 0o700
	fileMode = 0o600
	docsDir  = "docs"
	digestA  = "@sha256:aa"
	digestB  = "@sha256:bb"
	images   = "tests/dockerfiles/"
	suffix   = ".Dockerfile"
)

// scan runs one of the case scans over a suite's text and gives each slip as
// "<line> <case> <kind>".
func scan(t *testing.T, scanner func(script) []slip, src string) []string {
	t.Helper()

	suite, err := parseScript("fixture_test.sh", src)
	if err != nil {
		t.Fatal(err)
	}

	slips := scanner(suite)

	out := make([]string, none, len(slips))
	for _, sl := range slips {
		out = append(out, strings.Join(strings.Split(sl.String(), bar)[:slipFields], bar))
	}

	return out
}

func wants(t *testing.T, got []string, want ...string) {
	t.Helper()

	if !slices.Equal(got, want) {
		t.Errorf("got  %q\nwant %q", got, want)
	}
}

// kindsOf is the kinds silentArms finds in a case of body, in order.
func kindsOf(t *testing.T, body string) string {
	t.Helper()

	rows := scan(t, script.silentArms, "function test_x() {\n"+body+"\n}\n")

	kinds := make([]string, none, len(rows))
	for _, row := range rows {
		kinds = append(kinds, strings.Split(row, bar)[slipKind])
	}

	return strings.Join(kinds, " ")
}

func TestSilentArms(t *testing.T) {
	t.Parallel()

	for _, each := range []struct{ name, body, kind string }{
		{"a bare last assertion", `[ "$a" = "$b" ]`, kindLast},
		{"a bare last condition over lines", "{ [ \"$a\" ] &&\n[ \"$b\" ]; }", kindLast},
		{"a last assertion that says why", `[ -n "$a" ] || _hi_why a`, ""},
		{"a reporter's name in quotes", `[ "$a" = 'echo hi; _hi_why' ]`, kindLast},
		{"text piped to a check", `printf '%s' "$a" | grep -q x`, kindLast},
		{"text sent to a file", `printf x >"$a"`, kindLast},
		{"text printed", `printf x`, ""},
		{"text printed on stderr", `echo x >&2`, ""},
		{"a last loop", "for a in b; do\n[ \"$a\" ]\ndone", ""},
		{"a silent return", "true || return 1\n_hi_why a", kindReturn},
		{"a return that says why", "true || _hi_because x || return 1\n_hi_why a", ""},
		{
			"a return after what a block printed",
			"true || {\n_hi_cecho x\nrm y\nreturn 1\n}\n_hi_why a", "",
		},
		{
			"a return four steps after a report",
			"_hi_why a\na=1\nb=1\nc=1\ntrue || return 1\n_hi_why a", kindReturn,
		},
		{"a reporter after its return", "true || return 1 || _hi_why a\n_hi_why a", kindReturn},
		{"a quoted return", "f 'return 1'\n_hi_why a", ""},
		{"a stub's return", "function f() { return 1; }\n_hi_why a", ""},
		{"a compared substitution", `[ "$(cat "$a")" = x ] || _hi_why a`, kindSubst},
		{
			"a substitution compared inside a subshell",
			"(\na=1\n[ \"$(f)\" = x ]\n) || _hi_why || return 1\n_hi_why a", kindSubst,
		},
		{
			"a substitution captured inside a subshell",
			"(\na=\"$(f)\"\n[ \"$a\" = x ] || _hi_why a\n) || _hi_why", "",
		},
		{"a compared arithmetic expansion", `[ "$((a + 1))" = 2 ] || _hi_why a`, ""},
		{"a dropped pipe", "printf x | grep y >/dev/null\n_hi_why a", kindDropped},
		{"a dropped negation", "! f\n_hi_why a", kindDropped},
		{"a dropped test with an && inside it", "[[ a && b ]]\n_hi_why a", kindDropped},
		{"a check an if takes", "if [ a ]; then\n_hi_why a\nfi", ""},
		{"a heredoc's text", "cat <<X\n[ a ]\nreturn 1\nX\n_hi_why a", ""},
	} {
		t.Run(each.name, func(t *testing.T) {
			t.Parallel()

			if got := kindsOf(t, each.body); got != each.kind {
				t.Errorf("found %q, want %q, in:\n%s", got, each.kind, each.body)
			}
		})
	}
}

func TestBareCases(t *testing.T) {
	t.Parallel()

	wants(t, scan(t, script.bareCases, `function _hi_w_case() {
  local dir=/x
  "$@"
}
function test_bare() {
  [ -n "$dir" ] || _hi_why dir
}
function test_wrapped() {
  [ -n "$dir" ] || _hi_why dir
}
function test_its_own() {
  local dir=/y
  [ -n "$dir" ] || _hi_why dir
}
function run() {
  _hi_check a test_bare
  _hi_check b _hi_w_case test_wrapped
  _hi_check c test_its_own
}
`), "fixture_test.sh:5|test_bare|wrapper")
}

func TestLoneFailures(t *testing.T) {
	t.Parallel()

	wants(t, scan(t, script.loneFailures, `function lone() {
  _hi_cecho "it failed" "$RED"
}
function beside() {
  _hi_cecho "it failed" "$BRRED"
  _hi_show_transcript "$out"
}
function green() {
  _hi_cecho "it passed" "$GREEN"
}
`), "fixture_test.sh:2|lone|transcript")
}

func TestSubjects(t *testing.T) {
	t.Parallel()

	suite, err := parseScript("x", `! _hi_a
true || ! X=1 _hi_b y
_hi_prints want Y="$z" _hi_c arg
_hi_says "a _hi_no" _hi_d
_hi_prints want cat _hi_no
echo '! _hi_no'
`)
	if err != nil {
		t.Fatal(err)
	}

	wants(t, suite.subjects(), "_hi_a", "_hi_b", "_hi_c", "_hi_d")
}

// sees is whether a pattern of table matches line.
func sees(table []spelling, line string) bool {
	return slices.ContainsFunc(table, func(row spelling) bool {
		return regexp.MustCompile(row.pattern).MatchString(line)
	})
}

// Each pattern sees the spelling it is for, and not the one to write instead.
func TestSpellings(t *testing.T) {
	t.Parallel()

	old, port, home := bash32(), portable(), homeDefault()
	for _, each := range []struct {
		table     []spelling
		bad, good string
	}{
		{old, `mapfile -t a`, `_hi_read_lines a`},
		{old, `declare -gA m`, `declare -a m`},
		{old, `local -n ref=x`, `local n=x`},
		{old, `x="${y,,}"`, `x="${y%,}"`},
		{old, `wait -n`, `wait "$n"`},
		{old, `${!a[@]+"${!a[@]}"}`, `"${!a[@]}"`},
		{old, `${x//${m%%/*}/y}`, `${x//$d/y}`},
		{port, `echo -e x`, `printf x`},
		{port, `date +%-e`, `date +%e`},
		{port, `sed -n -r p`, `sed -E p`},
		{port, `sed -i p f`, `sed -n p f`},
		{port, `grep -oP x`, `grep -oE x`},
		{port, `readlink -f x`, `readlink x`},
		{port, `xargs -0 -r rm`, `xargs -0 rm`},
		{port, `head -n -1`, `head -n 1`},
		{port, `sed 's/a\|b/x/'`, `sed -E 's/a\|b/x/'`},
		{port, `grep 'a\|b'`, `grep -E 'a\|b'`},
		{port, `printf -v x ''`, `printf -v x '%s' ''`},
		{port, `awk '{ gensub(/a/, "b") }'`, `awk '{ gsub(/a/, "b") }'`},
		{port, `mktemp -t hi.name`, `mktemp -t hi.name.XXXXXX`},
		{home, `${_HI_HOME:-$HOME}`, `${_HI_HOME:-$dir}`},
		{home, `set -gx _HI_HOME ~`, `set -gx _HI_HOME $dir`},
	} {
		if !sees(each.table, each.bad) {
			t.Errorf("no pattern sees %s", each.bad)
		}

		if sees(each.table, each.good) {
			t.Errorf("a pattern takes %s", each.good)
		}
	}
}

func TestLiquid(t *testing.T) {
	t.Parallel()

	page := "{{ x }}\n<!-- {% raw %} -->\n{{ y }}\n<!-- {% endraw %} -->\n{% z\n{% raw %}"
	bad := liquid("a.md", strings.Split(page, newline))

	got := make([]string, none, len(bad))
	for _, red := range bad {
		got = append(got, red.label)
	}

	wants(t, got, "liquid docs: a.md:1", "liquid docs: a.md:5",
		"liquid docs: a.md unclosed {% raw %}")
}

func TestLinks(t *testing.T) {
	t.Parallel()

	page := "[a](b.md#c) ![d](<e.png> \"t\")\n[f]: g.md?h\n<a href=\"i/j\">\n`[k](l)`\n" +
		"```\n[m](n)\n```\n[o](https://p) [q](#r) [s](/t)"
	parsed := links(strings.Split(page, newline))

	got := make([]string, none, len(parsed))
	for _, each := range parsed {
		got = append(got, each.target)
	}

	wants(t, got, "b.md", "e.png", "g.md", "i/j")
}

func TestOffSite(t *testing.T) {
	t.Parallel()

	site := jekyll{dirs: []string{"docs/tapes/"}, files: []string{"docs/tldr.md"}, gifs: true}
	for _, each := range []struct {
		dir, target string
		off         bool
	}{
		{docsDir, "HELP.md", false},
		{docsDir, "../README.md", false},
		{docsDir, "../..", true},
		{".", "../x", true},
		{docsDir, "../.github/x.yml", true},
		{docsDir, "tldr.md", true},
		{docsDir, "tapes", true},
		{docsDir, "tapes/generate.sh", true},
		{docsDir, "tapes/demo.gif", false},
	} {
		if why := site.offSite(each.dir, each.target); (why != "") != each.off {
			t.Errorf("%s from %s: %q", each.target, each.dir, why)
		}
	}

	site.gifs = false
	if site.offSite(docsDir, "tapes/demo.gif") == "" {
		t.Error("a GIF is on the site with no overlay to put it there")
	}
}

func TestRosterRows(t *testing.T) {
	t.Parallel()

	lines := []string{
		"# x", "", "eval|a.sh|own|eval \"$x|y\"", "eval|a.sh|mine|eval z", "rm -r|a.sh|2",
	}
	wants(t, rosterRows(lines),
		`eval|a.sh|eval "$x|y"`, "unknown|eval|a.sh|mine|eval z", "rm -r|a.sh|2")
}

// plant is a tree of the given files.
func plant(t *testing.T, files map[string]string) *tree {
	t.Helper()

	root := t.TempDir()
	planted := maps.Clone(files)
	planted[hiScript] += newline

	for rel, text := range planted {
		dest := filepath.Join(root, rel)

		// gosec reads a taint into some of a test's own paths and not others,
		// so each passes it, and nolintlint where gosec had nothing to say
		//nolint:gosec,nolintlint // G703: the test's own folder
		err := os.MkdirAll(filepath.Dir(dest), dirMode)
		if err != nil {
			t.Fatal(err)
		}

		//nolint:gosec,nolintlint // G703: the test's own folder
		err = os.WriteFile(dest, []byte(text), fileMode)
		if err != nil {
			t.Fatal(err)
		}
	}

	checkout, err := openTree(root)
	if err != nil {
		t.Fatal(err)
	}

	return checkout
}

// reds is the label of each red row a check writes over a tree.
func reds(t *testing.T, run func(*tree, *report) error, files map[string]string) []string {
	t.Helper()

	var out bytes.Buffer

	err := run(plant(t, files), newReport(&out))
	if err != nil {
		t.Fatal(err)
	}

	var labels []string

	for line := range strings.SplitSeq(out.String(), newline) {
		if fields := strings.Split(line, tab); fields[first] == "fail" {
			labels = append(labels, fields[recordLabel])
		}
	}

	return labels
}

func TestDockerfiles(t *testing.T) {
	t.Parallel()

	wants(t, reds(t, checkDockerfiles, map[string]string{
		"tests/a_test.sh": "_hi_dockerfile used\n_hi_dockerfile \"fw-$x\"\n" +
			"_hi_dockerfile \"gone\"\n",
		images + "used" + suffix:   "# x\nFROM a\n",
		images + "fw-x" + suffix:   "ARG a\n",
		images + "orphan" + suffix: "FROM a\n",
		images + "part" + suffix:   "RUN a\n",
	}), images+"orphan (orphaned)", images+"part (no FROM)", images+"gone (referenced, missing)")
}

func TestImagePins(t *testing.T) {
	t.Parallel()

	files := map[string]string{
		"common/core.sh":      "_HI_PROMPT_TABLE=(\n  'starship|bash'\n)\n",
		images + "a" + suffix: "FROM bash:5" + digestA + "\n",
		images + "b" + suffix: "FROM bash:5" + digestB + "\n",
		"tests/x.sh": "# run bash:3\nrun bash:5 \"bash:starship\" no:bash:ssh\n" +
			"run bash:4\n",
	}
	wants(t, reds(t, checkImageTags, files), "image tag drift: bash (pinned bash:5)")
	wants(t, reds(t, checkImageDigests, files), "image digest drift: bash:5")
}

func TestGlossaryTags(t *testing.T) {
	t.Parallel()

	tag := "# GLOSSARY" + ": "
	wants(t, reds(t, checkGlossaryTags, map[string]string{
		glossary:         "## HI.01 a\n## HI.02 b\n",
		"common/core.sh": tag + "HI.01 a + HI.09\n",
		"docs/x.md":      tag + "HI.77\n",
	}), "GLOSSARY tag: HI.09", "GLOSSARY entry: HI.02 unreferenced")
}

func TestPortablePairs(t *testing.T) {
	t.Parallel()

	wants(t, reds(t, checkPortablePairs, map[string]string{
		hiScript:        "set -euo pipefail\na | grep -q b\na || grep -q b\n",
		"common/off.sh": "set -euo pipefail\nset +euo pipefail\n",
		"tests/a.sh":    "a | grep -q b\nstat -c %a f || stat -f %Lp f\nstat -c %a f\n",
	}), "one-userland spelling: stat -c without stat -f", "strict mode left on (HI.15): hi.sh",
		"one-userland spelling: a pipe into grep -q under pipefail")
}

// A field with a tab or nothing in it would shift the columns the shell reads.
func TestRecords(t *testing.T) {
	t.Parallel()

	var out bytes.Buffer

	rep := newReport(&out)
	rep.check("fine")
	rep.check("", finding{verdict: "", left: "a\tb", label: "", text: []string{""}})
	rep.end()

	if want := "ok\tfine\nfail\tFAILED\t-\ta b\ntext\t-\nend\t2\t1\n"; out.String() != want {
		t.Errorf("got %q, want %q", out.String(), want)
	}
}
