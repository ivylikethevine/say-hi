package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
)

// checkIgnoredPayload asks git itself for a shipped file .gitignore swallows.
// One never reaches a commit, and nothing local notices, since the suites read
// the working tree.
func checkIgnoredPayload(t *tree, r *report) error {
	_, noGit := exec.LookPath("git")
	if st, err := os.Stat(filepath.Join(t.root, ".git")); err != nil || !st.IsDir() || noGit != nil {
		r.skip("shipped files vs .gitignore", "no git checkout")
		return nil
	}
	cmd := exec.Command("git", "-C", t.root, "check-ignore", "--stdin")
	cmd.Stdin = strings.NewReader(strings.Join(t.under("common", "config", "scripts", "hi.sh", "load.sh"), "\n") + "\n")
	cmd.Stderr = os.Stderr
	out, err := cmd.Output()
	// 1 is git's "none of them"
	var exit *exec.ExitError
	if err != nil && (!errors.As(err, &exit) || exit.ExitCode() != 1) {
		return fmt.Errorf("git check-ignore: %w", err)
	}
	var bad []finding
	for _, f := range strings.Fields(string(out)) {
		bad = append(bad, finding{verdict: ignored, left: f, label: "gitignored shipped file: " + f})
	}
	r.check("every file under common/, config/, scripts/ is tracked", bad...)
	return nil
}

// checkContainerFamily holds the docker-compatible CLIs (GLOSSARY, HI.51) to
// one list. core.sh's is read by hi.sh and header.sh; targets.sh is standalone
// POSIX and cannot source it. A member in one alone would list on TAB and
// refuse to connect, or connect and never be probed.
func checkContainerFamily(t *tree, r *report) error {
	core, err := t.scalar("common/core.sh", "_HI_CONTAINER_CLIS")
	if err != nil {
		return err
	}
	targets, err := t.scalar("common/targets.sh", "clis")
	if err != nil {
		return err
	}
	var bad []finding
	if core == "" {
		bad = append(bad, finding{
			left:  "common/core.sh: no $_HI_CONTAINER_CLIS where one is expected",
			label: "container family: common/core.sh has no list",
		})
	}
	r.check("common/core.sh: "+core, bad...)
	bad = nil
	switch {
	case targets == "":
		bad = append(bad, finding{
			left:  "common/targets.sh: no family list where one is expected",
			label: "container family: common/targets.sh has no list",
		})
	case core != "" && targets != core:
		bad = append(bad, finding{
			left:  "common/targets.sh: " + targets,
			label: "container family: common/targets.sh drifted",
		})
	}
	r.check("common/targets.sh: "+targets, bad...)
	return nil
}

var runtimeFallback = regexp.MustCompile(`(?m)="\$\{TMPDIR:-/tmp\}/hi-\$[A-Za-z_][A-Za-z0-9_]*"$`)

// checkRuntimeDir holds core.sh's _hi_runtime_dir and targets.sh's cache_dir
// to building the same directory with the same guards. They cannot share code
// (targets.sh sources nothing), and parting would fail nothing: it would put
// two caches in two places, or drop a guard on a shared /tmp. The guards are
// asserted and not diffed, since the dialects differ.
func checkRuntimeDir(t *tree, r *report) error {
	for _, f := range []struct{ rel, owner string }{
		{"common/core.sh", "! -O "},
		{"common/targets.sh", "ls -ldn"},
	} {
		text, err := t.text(f.rel)
		if err != nil {
			return err
		}
		var bad []finding
		if !runtimeFallback.MatchString(text) {
			bad = append(bad, finding{
				left:  f.rel + ": no ${TMPDIR:-/tmp}/hi-<uid> fallback",
				label: "runtime dir: " + f.rel + " has no fallback path",
			})
		} else {
			for _, guard := range []string{"XDG_RUNTIME_DIR", "mkdir -m 700", f.owner} {
				if !strings.Contains(text, guard) {
					bad = append(bad, finding{
						left:  fmt.Sprintf("%s: lost the '%s' guard", f.rel, guard),
						label: fmt.Sprintf("runtime dir: %s lost '%s'", f.rel, guard),
					})
				}
			}
		}
		r.check(f.rel+": ${TMPDIR:-/tmp}/hi-$UID", bad...)
	}
	return nil
}

// mise.toml's versions of these are copies of a workflow's line, and a bump to
// the home alone would leave `mise install` handing a developer a tool CI does
// not run. The CI tools need no row: CI installs them from the same lock.
var misePins = []struct {
	tool string
	home string
	line *regexp.Regexp
}{
	{"node", "ci.yml", regexp.MustCompile(`(?m)^ *node-version: "([0-9.]*)"`)},
	{"go", "ci.yml", regexp.MustCompile(`(?m)^ *go-version: "([0-9.]*)"`)},
	{"bashcov", "coverage.yml", regexp.MustCompile(`(?m)^ *BASHCOV_VERSION: "([0-9.]*)"`)},
	{"vhs", "demos.yml", regexp.MustCompile(`(?m)^ *version: v([0-9.]*)$`)},
}

var miseRow = regexp.MustCompile(`^"?([^" ]+)"? = "([^"]*)"`)

func checkMise(t *tree, r *report) error {
	lines, err := t.lines("mise.toml")
	if err != nil {
		return err
	}
	tools, inside := map[string]string{}, false
	for _, line := range lines {
		if strings.HasPrefix(line, "[") {
			inside = line == "[tools]"
		} else if m := miseRow.FindStringSubmatch(line); inside && m != nil {
			tools[strings.TrimPrefix(m[1], "gem:")] = m[2]
		}
	}
	for _, pin := range misePins {
		text, err := t.text(".github/workflows/" + pin.home)
		if err != nil {
			return err
		}
		want := ""
		if m := pin.line.FindStringSubmatch(text); m != nil {
			want = m[1]
		}
		got, listed := tools[pin.tool]
		var bad []finding
		switch {
		case want == "":
			bad = append(bad, finding{
				left:  pin.tool + ": no pin found in " + pin.home,
				label: "mise: " + pin.home + " has no " + pin.tool + " pin",
			})
		case !listed:
			bad = append(bad, finding{
				left:  fmt.Sprintf("%s: %s pins %s, and mise.toml does not list it", pin.tool, pin.home, want),
				label: fmt.Sprintf("mise: %s missing (add it at %s)", pin.tool, want),
			})
		case got != want:
			bad = append(bad, finding{
				left:  fmt.Sprintf("%s: the mise config has %s, %s pins %s", pin.tool, got, pin.home, want),
				label: fmt.Sprintf("mise: %s %s is not %s's %s", pin.tool, got, pin.home, want),
			})
		}
		r.check(fmt.Sprintf("%s %s (%s)", pin.tool, got, pin.home), bad...)
	}
	return nil
}

// A pin is one digest-pinned FROM of tests/dockerfiles/.
type pin struct {
	image, tag, digest string
	file               string
}

var pinnedFrom = regexp.MustCompile(`^FROM ([^:@ ]*):([^@ ]*)@(sha256:[0-9a-f]*)`)

func (t *tree) dockerfiles() []string {
	return t.list(func(rel string) bool {
		return strings.HasPrefix(rel, "tests/dockerfiles/") && path.Ext(rel) == ".Dockerfile"
	})
}

func (t *tree) pins() ([]pin, error) {
	var out []pin
	for _, rel := range t.dockerfiles() {
		lines, err := t.lines(rel)
		if err != nil {
			return nil, err
		}
		for _, line := range lines {
			if m := pinnedFrom.FindStringSubmatch(line); m != nil {
				out = append(out, pin{m[1], m[2], m[3], rel})
			}
		}
	}
	return out, nil
}

// checkImageTags holds every plain image tag in shell and YAML to being one of
// the pinned tags, since a digest bump lands in a Dockerfile and would leave
// it behind, testing two distro versions at once. One of the tags, not the
// tag: debian and ubuntu are each pinned twice on purpose.
//
// A tag counts only where it reads like an image: after a space, `=`, or a
// quote, in a line that is no comment. `nobash:alpine:ssh_fallback` is a case
// spec and `bash:starship` a prompt tool's entry. Prose names old versions on
// purpose, so no Markdown is read.
func checkImageTags(t *tree, r *report) error {
	pins, err := t.pins()
	if err != nil {
		return err
	}
	table, err := t.array("common/core.sh", "_HI_PROMPT_TABLE")
	if err != nil {
		return err
	}
	notTags := []string{"hi"}
	for _, row := range table {
		name, _, _ := strings.Cut(row, "|")
		notTags = append(notTags, name)
	}
	tags := map[string][]string{}
	for _, p := range pins {
		if !slices.Contains(tags[p.image], p.tag) {
			tags[p.image] = append(tags[p.image], p.tag)
		}
	}
	files := t.source(func(rel string) bool {
		return hasExt(".sh", ".yml")(rel) && !slices.Contains(strings.Split(path.Dir(rel), "/"), "dockerfiles")
	})
	for _, image := range sortedKeys(tags) {
		slices.Sort(tags[image])
		re := regexp.MustCompile(`[ ="']` + regexp.QuoteMeta(image) + `:([A-Za-z0-9][A-Za-z0-9._-]*)`)
		stray := slices.DeleteFunc(code(t.grep(re, files)), func(h hit) bool {
			return !slices.ContainsFunc(re.FindAllStringSubmatch(h.text, -1), func(m []string) bool {
				return !slices.Contains(tags[image], m[1]) && !slices.Contains(notTags, m[1])
			})
		})
		names := image + ":" + strings.Join(tags[image], " "+image+":")
		var bad []finding
		if len(stray) > 0 {
			bad = append(bad, finding{
				left:  fmt.Sprintf("%s: a tag matches no pin (%s)", image, names),
				label: fmt.Sprintf("image tag drift: %s (pinned %s)", image, names),
				text:  hitLines(stray),
			})
		}
		r.check(fmt.Sprintf("%s: every tag is one of the pins (%s)", image, names), bad...)
	}
	return nil
}

// checkImageDigests is what checkImageTags cannot see, having dropped the
// digests: one image:tag pinned two ways in two files.
func checkImageDigests(t *tree, r *report) error {
	pins, err := t.pins()
	if err != nil {
		return err
	}
	digests := map[string]map[string][]string{}
	for _, p := range pins {
		name := p.image + ":" + p.tag
		if digests[name] == nil {
			digests[name] = map[string][]string{}
		}
		digests[name][p.digest] = append(digests[name][p.digest], p.file)
	}
	var bad []finding
	for _, name := range sortedKeys(digests) {
		if len(digests[name]) < 2 {
			continue
		}
		f := finding{left: name + ": more than one digest pinned", label: "image digest drift: " + name}
		for _, digest := range sortedKeys(digests[name]) {
			for _, file := range digests[name][digest] {
				f.text = append(f.text, digest+": "+file)
			}
		}
		bad = append(bad, f)
	}
	r.check("every pinned image:tag agrees on one digest", bad...)
	return nil
}

var (
	// a mention in a comment counts: deleting the file would strand that prose
	stemCall = regexp.MustCompile(`_hi_dockerfile (?:"([a-z0-9-]+)"|([a-z0-9-]+))`)
	// `_hi_dockerfile "<prefix>$..."`, of which only the literal half is known
	stemPrefix = regexp.MustCompile(`_hi_dockerfile "([a-z0-9-]*)\$`)
	stemPath   = regexp.MustCompile(`dockerfiles/([a-z0-9-]+)\.Dockerfile`)
	blankLine  = regexp.MustCompile(`^[[:space:]]*(#|$)`)
)

// checkDockerfiles holds tests/dockerfiles/ and its callers to each other: an
// orphan, or a caller naming a file that is not there, would otherwise surface
// as an image that did not build, on a machine with a container backend. The
// suites name a stem through _hi_dockerfile; docs/tapes/fixtures.sh, which
// does not source the harness, spells the path.
func checkDockerfiles(t *tree, r *report) error {
	var stems, prefixes []string
	scripts := t.source(hasExt(".sh"))
	for _, h := range t.grep(stemCall, scripts) {
		for _, m := range stemCall.FindAllStringSubmatch(h.text, -1) {
			stems = append(stems, m[1]+m[2])
		}
	}
	for _, h := range t.grep(stemPrefix, scripts) {
		for _, m := range stemPrefix.FindAllStringSubmatch(h.text, -1) {
			if m[1] != "" {
				prefixes = append(prefixes, m[1])
			}
		}
	}
	// one Dockerfile naming another is not a caller
	for _, h := range t.grep(stemPath, t.source(func(rel string) bool {
		return !slices.Contains(strings.Split(path.Dir(rel), "/"), "dockerfiles")
	})) {
		for _, m := range stemPath.FindAllStringSubmatch(h.text, -1) {
			stems = append(stems, m[1])
		}
	}
	slices.Sort(stems)
	stems = slices.Compact(stems)

	for _, rel := range t.dockerfiles() {
		stem := strings.TrimSuffix(path.Base(rel), ".Dockerfile")
		lines, err := t.lines(rel)
		if err != nil {
			return err
		}
		first := "nothing"
		for _, line := range lines {
			if !blankLine.MatchString(line) {
				first = strings.Fields(line)[0]
				break
			}
		}
		called := slices.Contains(stems, stem) ||
			slices.ContainsFunc(prefixes, func(p string) bool { return strings.HasPrefix(stem, p) })
		var bad []finding
		switch {
		// a fragment for a suite to assemble at build time
		case first != "FROM" && first != "ARG":
			bad = append(bad, finding{
				left:  stem + ": starts with " + first + ", not FROM or ARG",
				label: "tests/dockerfiles/" + stem + " (no FROM)",
			})
		case !called:
			bad = append(bad, finding{
				left:  stem + ": no caller references it",
				label: "tests/dockerfiles/" + stem + " (orphaned)",
			})
		}
		r.check(stem, bad...)
	}
	for _, stem := range stems {
		var bad []finding
		if !t.has("tests/dockerfiles/" + stem + ".Dockerfile") {
			bad = append(bad, finding{
				left:  "referenced " + stem + ": no such file in tests/dockerfiles/",
				label: "tests/dockerfiles/" + stem + " (referenced, missing)",
			})
		}
		r.check("referenced "+stem, bad...)
	}
	return nil
}
