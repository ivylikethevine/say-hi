package main

import (
	"bytes"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"testing"
)

// scan runs one of the case scans over a suite's text and gives each slip as
// "<line> <case> <kind>".
func scan(t *testing.T, by func(script) []slip, src string) []string {
	t.Helper()
	s, err := parseScript("fixture_test.sh", src)
	if err != nil {
		t.Fatal(err)
	}
	var out []string
	for _, sl := range by(s) {
		out = append(out, strings.Join(strings.Split(sl.String(), "|")[:3], "|"))
	}
	return out
}

func wants(t *testing.T, got []string, want ...string) {
	t.Helper()
	if !slices.Equal(got, want) {
		t.Errorf("got  %q\nwant %q", got, want)
	}
}

func TestSilentArms(t *testing.T) {
	for _, c := range []struct{ name, body, kind string }{
		{"a bare last assertion", `[ "$a" = "$b" ]`, "last"},
		{"a bare last condition over lines", "{ [ \"$a\" ] &&\n[ \"$b\" ]; }", "last"},
		{"a last assertion that says why", `[ -n "$a" ] || _hi_why a`, ""},
		{"a reporter's name in quotes", `[ "$a" = 'echo hi; _hi_why' ]`, "last"},
		{"text piped to a check", `printf '%s' "$a" | grep -q x`, "last"},
		{"text sent to a file", `printf x >"$a"`, "last"},
		{"text printed", `printf x`, ""},
		{"text printed on stderr", `echo x >&2`, ""},
		{"a last loop", "for a in b; do\n[ \"$a\" ]\ndone", ""},
		{"a silent return", "true || return 1\n_hi_why a", "return"},
		{"a return that says why", "true || _hi_because x || return 1\n_hi_why a", ""},
		{"a return after what a block printed", "true || {\n_hi_cecho x\nrm y\nreturn 1\n}\n_hi_why a", ""},
		{"a return four steps after a report", "_hi_why a\na=1\nb=1\nc=1\ntrue || return 1\n_hi_why a", "return"},
		{"a reporter after its return", "true || return 1 || _hi_why a\n_hi_why a", "return"},
		{"a quoted return", "f 'return 1'\n_hi_why a", ""},
		{"a stub's return", "function f() { return 1; }\n_hi_why a", ""},
		{"a compared substitution", `[ "$(cat "$a")" = x ] || _hi_why a`, "subst"},
		{"a substitution compared inside a subshell", "(\na=1\n[ \"$(f)\" = x ]\n) || _hi_why || return 1\n_hi_why a", "subst"},
		{"a substitution captured inside a subshell", "(\na=\"$(f)\"\n[ \"$a\" = x ] || _hi_why a\n) || _hi_why", ""},
		{"a compared arithmetic expansion", `[ "$((a + 1))" = 2 ] || _hi_why a`, ""},
		{"a dropped pipe", "printf x | grep y >/dev/null\n_hi_why a", "dropped"},
		{"a dropped negation", "! f\n_hi_why a", "dropped"},
		{"a dropped test with an && inside it", "[[ a && b ]]\n_hi_why a", "dropped"},
		{"a check an if takes", "if [ a ]; then\n_hi_why a\nfi", ""},
		{"a heredoc's text", "cat <<X\n[ a ]\nreturn 1\nX\n_hi_why a", ""},
	} {
		t.Run(c.name, func(t *testing.T) {
			var kinds []string
			for _, row := range scan(t, script.silentArms, "function test_x() {\n"+c.body+"\n}\n") {
				kinds = append(kinds, strings.Split(row, "|")[2])
			}
			if got := strings.Join(kinds, " "); got != c.kind {
				t.Errorf("found %q, want %q, in:\n%s", got, c.kind, c.body)
			}
		})
	}
}

func TestBareCases(t *testing.T) {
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
	s, err := parseScript("x", `! _hi_a
true || ! X=1 _hi_b y
_hi_prints want Y="$z" _hi_c arg
_hi_says "a _hi_no" _hi_d
_hi_prints want cat _hi_no
echo '! _hi_no'
`)
	if err != nil {
		t.Fatal(err)
	}
	wants(t, s.subjects(), "_hi_a", "_hi_b", "_hi_c", "_hi_d")
}

// Each pattern sees the spelling it is for, and not the one to write instead.
func TestSpellings(t *testing.T) {
	for _, c := range []struct {
		table     []spelling
		bad, good string
	}{
		{bash32, `mapfile -t a`, `_hi_read_lines a`},
		{bash32, `declare -gA m`, `declare -a m`},
		{bash32, `local -n ref=x`, `local n=x`},
		{bash32, `x="${y,,}"`, `x="${y%,}"`},
		{bash32, `wait -n`, `wait "$n"`},
		{bash32, `${!a[@]+"${!a[@]}"}`, `"${!a[@]}"`},
		{bash32, `${x//${m%%/*}/y}`, `${x//$d/y}`},
		{portable, `echo -e x`, `printf x`},
		{portable, `date +%-e`, `date +%e`},
		{portable, `sed -n -r p`, `sed -E p`},
		{portable, `sed -i p f`, `sed -n p f`},
		{portable, `grep -oP x`, `grep -oE x`},
		{portable, `readlink -f x`, `readlink x`},
		{portable, `xargs -0 -r rm`, `xargs -0 rm`},
		{portable, `head -n -1`, `head -n 1`},
		{portable, `sed 's/a\|b/x/'`, `sed -E 's/a\|b/x/'`},
		{portable, `grep 'a\|b'`, `grep -E 'a\|b'`},
		{portable, `printf -v x ''`, `printf -v x '%s' ''`},
		{portable, `awk '{ gensub(/a/, "b") }'`, `awk '{ gsub(/a/, "b") }'`},
		{portable, `mktemp -t hi.name`, `mktemp -t hi.name.XXXXXX`},
		{homeDefault, `${_HI_HOME:-$HOME}`, `${_HI_HOME:-$dir}`},
		{homeDefault, `set -gx _HI_HOME ~`, `set -gx _HI_HOME $dir`},
	} {
		seen := func(line string) bool {
			return slices.ContainsFunc(c.table, func(s spelling) bool { return regexp.MustCompile(s.pattern).MatchString(line) })
		}
		if !seen(c.bad) {
			t.Errorf("no pattern sees %s", c.bad)
		}
		if seen(c.good) {
			t.Errorf("a pattern takes %s", c.good)
		}
	}
}

func TestLiquid(t *testing.T) {
	var got []string
	for _, f := range liquid("a.md", strings.Split("{{ x }}\n<!-- {% raw %} -->\n{{ y }}\n<!-- {% endraw %} -->\n{% z\n{% raw %}", "\n")) {
		got = append(got, f.label)
	}
	wants(t, got, "liquid docs: a.md:1", "liquid docs: a.md:5", "liquid docs: a.md unclosed {% raw %}")
}

func TestLinks(t *testing.T) {
	page := "[a](b.md#c) ![d](<e.png> \"t\")\n[f]: g.md?h\n<a href=\"i/j\">\n`[k](l)`\n```\n[m](n)\n```\n[o](https://p) [q](#r) [s](/t)"
	var got []string
	for _, l := range links(strings.Split(page, "\n")) {
		got = append(got, l.target)
	}
	wants(t, got, "b.md", "e.png", "g.md", "i/j")
}

func TestOffSite(t *testing.T) {
	j := jekyll{dirs: []string{"docs/tapes/"}, files: []string{"docs/tldr.md"}}
	for _, c := range []struct {
		dir, target string
		off         bool
	}{
		{"docs", "HELP.md", false},
		{"docs", "../README.md", false},
		{"docs", "../..", true},
		{".", "../x", true},
		{"docs", "../.github/x.yml", true},
		{"docs", "tldr.md", true},
		{"docs", "tapes", true},
		{"docs", "tapes/generate.sh", true},
		{"docs", "tapes/demo.gif", false},
	} {
		if why := j.offSite(c.dir, c.target, true); (why != "") != c.off {
			t.Errorf("%s from %s: %q", c.target, c.dir, why)
		}
	}
	if j.offSite("docs", "tapes/demo.gif", false) == "" {
		t.Error("a GIF is on the site with no overlay to put it there")
	}
}

func TestRosterRows(t *testing.T) {
	wants(t, rosterRows([]string{"# x", "", "eval|a.sh|own|eval \"$x|y\"", "eval|a.sh|mine|eval z", "rm -r|a.sh|2"}),
		`eval|a.sh|eval "$x|y"`, "unknown|eval|a.sh|mine|eval z", "rm -r|a.sh|2")
}

// plant is a tree of the given files.
func plant(t *testing.T, files map[string]string) *tree {
	t.Helper()
	root := t.TempDir()
	files["hi.sh"] += "\n"
	for rel, text := range files {
		p := filepath.Join(root, rel)
		if err := os.MkdirAll(filepath.Dir(p), 0o700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(text), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	tr, err := openTree(root)
	if err != nil {
		t.Fatal(err)
	}
	return tr
}

// reds is the label of each red row a check writes over a tree.
func reds(t *testing.T, run func(*tree, *report) error, files map[string]string) []string {
	t.Helper()
	var out bytes.Buffer
	if err := run(plant(t, files), &report{out: &out}); err != nil {
		t.Fatal(err)
	}
	var labels []string
	for _, line := range strings.Split(out.String(), "\n") {
		if f := strings.Split(line, "\t"); f[0] == "fail" {
			labels = append(labels, f[2])
		}
	}
	return labels
}

const (
	digestA = "@sha256:aa"
	digestB = "@sha256:bb"
	images  = "tests/dockerfiles/"
	suffix  = ".Dockerfile"
)

func TestDockerfiles(t *testing.T) {
	wants(t, reds(t, checkDockerfiles, map[string]string{
		"tests/a_test.sh":          "_hi_dockerfile used\n_hi_dockerfile \"fw-$x\"\n_hi_dockerfile \"gone\"\n",
		images + "used" + suffix:   "# x\nFROM a\n",
		images + "fw-x" + suffix:   "ARG a\n",
		images + "orphan" + suffix: "FROM a\n",
		images + "part" + suffix:   "RUN a\n",
	}), images+"orphan (orphaned)", images+"part (no FROM)", images+"gone (referenced, missing)")
}

func TestImagePins(t *testing.T) {
	files := map[string]string{
		"common/core.sh":      "_HI_PROMPT_TABLE=(\n  'starship|bash'\n)\n",
		images + "a" + suffix: "FROM bash:5" + digestA + "\n",
		images + "b" + suffix: "FROM bash:5" + digestB + "\n",
		"tests/x.sh":          "# run bash:3\nrun bash:5 \"bash:starship\" no:bash:ssh\nrun bash:4\n",
	}
	wants(t, reds(t, checkImageTags, files), "image tag drift: bash (pinned bash:5)")
	wants(t, reds(t, checkImageDigests, files), "image digest drift: bash:5")
}

func TestGlossaryTags(t *testing.T) {
	tag := "# GLOSSARY" + ": "
	wants(t, reds(t, checkGlossaryTags, map[string]string{
		glossary:         "## HI.01 a\n## HI.02 b\n",
		"common/core.sh": tag + "HI.01 a + HI.09\n",
		"docs/x.md":      tag + "HI.77\n",
	}), "GLOSSARY tag: HI.09", "GLOSSARY entry: HI.02 unreferenced")
}

func TestPortablePairs(t *testing.T) {
	wants(t, reds(t, checkPortablePairs, map[string]string{
		"hi.sh":         "set -euo pipefail\na | grep -q b\na || grep -q b\n",
		"common/off.sh": "set -euo pipefail\nset +euo pipefail\n",
		"tests/a.sh":    "a | grep -q b\nstat -c %a f || stat -f %Lp f\nstat -c %a f\n",
	}), "one-userland spelling: stat -c without stat -f", "strict mode left on (HI.15): hi.sh",
		"one-userland spelling: a pipe into grep -q under pipefail")
}

// A field with a tab or nothing in it would shift the columns the shell reads.
func TestRecords(t *testing.T) {
	var out bytes.Buffer
	r := &report{out: &out}
	r.check("fine")
	r.check("", finding{left: "a\tb", text: []string{""}})
	r.end()
	if want := "ok\tfine\nfail\tFAILED\t-\ta b\ntext\t-\nend\t2\t1\n"; out.String() != want {
		t.Errorf("got %q, want %q", out.String(), want)
	}
}
