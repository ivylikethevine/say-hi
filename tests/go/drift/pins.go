package main

import (
	"context"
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

const (
	coreFile    = "common/core.sh"
	targetsFile = "common/targets.sh"
	// dockerDir holds the test images, each a stem and dockerSuffix.
	dockerDir    = "tests/dockerfiles/"
	dockerSuffix = ".Dockerfile"
	// colon parts an image from its tag, labelSep a row's subject from the rest.
	colon    = ":"
	labelSep = ": "
	// gitNone is git check-ignore's exit when it ignores none of the paths.
	gitNone = 1
	// pinImage, pinTag and pinDigest are a pinned FROM's groups.
	pinImage  = 1
	pinTag    = 2
	pinDigest = 3
)

func hasGit() bool {
	_, err := exec.LookPath("git")

	return err == nil
}

func isDir(at string) bool {
	//nolint:gosec // G703: the checkout the command line names, read and never written
	info, err := os.Stat(at)

	return err == nil && info.IsDir()
}

// checkIgnoredPayload asks git itself for a shipped file .gitignore swallows.
// One never reaches a commit, and nothing local notices, since the suites read
// the working tree.
func checkIgnoredPayload(src *tree, rep *report) error {
	if !isDir(filepath.Join(src.root, ".git")) || !hasGit() {
		rep.skip("shipped files vs .gitignore", "no git checkout")

		return nil
	}

	shipped := src.under("common", "config", "scripts", "hi.sh", "load.sh")
	//nolint:gosec // G204: git, over the checkout the command line names
	cmd := exec.CommandContext(context.Background(),
		"git", "-C", src.root, "check-ignore", "--stdin")
	cmd.Stdin = strings.NewReader(strings.Join(shipped, newline) + newline)
	cmd.Stderr = os.Stderr

	out, err := cmd.Output()

	var exit *exec.ExitError
	if err != nil && (!errors.As(err, &exit) || exit.ExitCode() != gitNone) {
		return fmt.Errorf("git check-ignore: %w", err)
	}

	var bad []finding

	for file := range strings.FieldsSeq(string(out)) {
		label := "gitignored shipped file: " + file
		bad = append(bad, finding{verdict: ignored, left: file, label: label, text: nil})
	}

	rep.check("every file under common/, config/, scripts/ is tracked", bad...)

	return nil
}

// checkContainerFamily holds the docker-compatible CLIs (GLOSSARY, HI.51) to
// one list. core.sh's is read by hi.sh and header.sh; targets.sh is standalone
// POSIX and cannot source it. A member in one alone would list on TAB and
// refuse to connect, or connect and never be probed.
func checkContainerFamily(src *tree, rep *report) error {
	core, err := src.scalar(coreFile, "_HI_CONTAINER_CLIS")
	if err != nil {
		return err
	}

	targets, err := src.scalar(targetsFile, "clis")
	if err != nil {
		return err
	}

	var bad []finding
	if core == "" {
		bad = append(bad, failure("common/core.sh: no $_HI_CONTAINER_CLIS where one is expected",
			"container family: common/core.sh has no list"))
	}

	rep.check(coreFile+labelSep+core, bad...)
	rep.check(targetsFile+labelSep+targets, familyDrift(core, targets)...)

	return nil
}

func familyDrift(core, targets string) []finding {
	switch {
	case targets == "":
		return []finding{failure("common/targets.sh: no family list where one is expected",
			"container family: common/targets.sh has no list")}
	case core != "" && targets != core:
		return []finding{failure("common/targets.sh: "+targets,
			"container family: common/targets.sh drifted")}
	default:
		return nil
	}
}

var runtimeFallback = regexp.MustCompile(`(?m)="\$\{TMPDIR:-/tmp\}/hi-\$[A-Za-z_][A-Za-z0-9_]*"$`)

// checkRuntimeDir holds core.sh's _hi_runtime_dir and targets.sh's cache_dir
// to building the same directory with the same guards. They cannot share code
// (targets.sh sources nothing), and parting would fail nothing: it would put
// two caches in two places, or drop a guard on a shared /tmp. The guards are
// asserted and not diffed, since the dialects differ.
func checkRuntimeDir(src *tree, rep *report) error {
	for _, copied := range []struct{ rel, owner string }{
		{coreFile, "! -O "},
		{targetsFile, "ls -ldn"},
	} {
		text, err := src.text(copied.rel)
		if err != nil {
			return err
		}

		rep.check(copied.rel+": ${TMPDIR:-/tmp}/hi-$UID",
			runtimeGuards(copied.rel, copied.owner, text)...)
	}

	return nil
}

func runtimeGuards(rel, owner, text string) []finding {
	if !runtimeFallback.MatchString(text) {
		return []finding{failure(rel+": no ${TMPDIR:-/tmp}/hi-<uid> fallback",
			"runtime dir: "+rel+" has no fallback path")}
	}

	var bad []finding

	for _, guard := range []string{"XDG_RUNTIME_DIR", "mkdir -m 700", owner} {
		if !strings.Contains(text, guard) {
			bad = append(bad, failure(fmt.Sprintf("%s: lost the '%s' guard", rel, guard),
				fmt.Sprintf("runtime dir: %s lost '%s'", rel, guard)))
		}
	}

	return bad
}

// A misePin is a tool mise.toml copies from a workflow's line.
type misePin struct {
	tool string
	home string
	line *regexp.Regexp
}

// misePins are mise.toml's copies of a workflow's line: a bump to the home
// alone would leave `mise install` handing a developer a tool CI does not
// run. The CI tools need no row: CI installs them from the same lock.
func misePins() []misePin {
	return []misePin{
		{"node", "ci.yml", regexp.MustCompile(`(?m)^ *node-version: "([0-9.]*)"`)},
		{"go", "ci.yml", regexp.MustCompile(`(?m)^ *go-version: "([0-9.]*)"`)},
		{"bashcov", "coverage.yml", regexp.MustCompile(`(?m)^ *BASHCOV_VERSION: "([0-9.]*)"`)},
		{"vhs", "demos.yml", regexp.MustCompile(`(?m)^ *version: v([0-9.]*)$`)},
	}
}

var miseRow = regexp.MustCompile(`^"?([^" ]+)"? = "([^"]*)"`)

// miseTools is mise.toml's [tools] table, a gem's under its plain name.
func miseTools(lines []string) map[string]string {
	tools := map[string]string{}
	inside := false

	for _, line := range lines {
		if strings.HasPrefix(line, "[") {
			inside = line == "[tools]"

			continue
		}

		if m := miseRow.FindStringSubmatch(line); inside && m != nil {
			tools[strings.TrimPrefix(m[group], "gem:")] = m[secondGroup]
		}
	}

	return tools
}

func checkMise(src *tree, rep *report) error {
	lines, err := src.lines("mise.toml")
	if err != nil {
		return err
	}

	tools := miseTools(lines)
	for _, pin := range misePins() {
		err = src.checkMisePin(rep, pin, tools)
		if err != nil {
			return err
		}
	}

	return nil
}

func (t *tree) checkMisePin(rep *report, pin misePin, tools map[string]string) error {
	text, err := t.text(".github/workflows/" + pin.home)
	if err != nil {
		return err
	}

	var want string
	if m := pin.line.FindStringSubmatch(text); m != nil {
		want = m[group]
	}

	rep.check(fmt.Sprintf("%s %s (%s)", pin.tool, tools[pin.tool], pin.home),
		pin.drift(want, tools)...)

	return nil
}

func (pin misePin) drift(want string, tools map[string]string) []finding {
	got, listed := tools[pin.tool]

	switch {
	case want == "":
		return []finding{failure(pin.tool+": no pin found in "+pin.home,
			"mise: "+pin.home+" has no "+pin.tool+" pin")}
	case !listed:
		return []finding{failure(
			fmt.Sprintf("%s: %s pins %s, and mise.toml does not list it", pin.tool, pin.home, want),
			fmt.Sprintf("mise: %s missing (add it at %s)", pin.tool, want))}
	case got != want:
		return []finding{failure(
			fmt.Sprintf("%s: the mise config has %s, %s pins %s", pin.tool, got, pin.home, want),
			fmt.Sprintf("mise: %s %s is not %s's %s", pin.tool, got, pin.home, want))}
	default:
		return nil
	}
}

// A pin is one digest-pinned FROM of tests/dockerfiles/.
type pin struct {
	image, tag, digest string
	file               string
}

var pinnedFrom = regexp.MustCompile(`^FROM ([^:@ ]*):([^@ ]*)@(sha256:[0-9a-f]*)`)

func (t *tree) dockerfiles() []string {
	return t.list(func(rel string) bool {
		return strings.HasPrefix(rel, dockerDir) && path.Ext(rel) == dockerSuffix
	})
}

// inDockerfiles is a file under a dockerfiles directory.
func inDockerfiles(rel string) bool {
	return slices.Contains(strings.Split(path.Dir(rel), slash), "dockerfiles")
}

func (t *tree) pins() ([]pin, error) {
	files := t.dockerfiles()

	out := make([]pin, none, len(files))
	for _, rel := range files {
		lines, err := t.lines(rel)
		if err != nil {
			return nil, err
		}

		out = append(out, pinsIn(rel, lines)...)
	}

	return out, nil
}

func pinsIn(rel string, lines []string) []pin {
	var out []pin

	for _, line := range lines {
		if m := pinnedFrom.FindStringSubmatch(line); m != nil {
			out = append(out, pin{m[pinImage], m[pinTag], m[pinDigest], rel})
		}
	}

	return out
}

// pinnedTags is each image's pinned tags, each once.
func pinnedTags(pins []pin) map[string][]string {
	tags := map[string][]string{}

	for _, p := range pins {
		if !slices.Contains(tags[p.image], p.tag) {
			tags[p.image] = append(tags[p.image], p.tag)
		}
	}

	return tags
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
func checkImageTags(src *tree, rep *report) error {
	pins, err := src.pins()
	if err != nil {
		return err
	}

	table, err := src.array(coreFile, "_HI_PROMPT_TABLE")
	if err != nil {
		return err
	}

	notTags := []string{"hi"}

	for _, row := range table {
		name, _, _ := strings.Cut(row, "|")
		notTags = append(notTags, name)
	}

	files := src.source(func(rel string) bool {
		return hasExt(".sh", ".yml")(rel) && !inDockerfiles(rel)
	})

	tags := pinnedTags(pins)
	for _, image := range sortedKeys(tags) {
		slices.Sort(tags[image])
		src.checkImageTag(rep, image, tags[image], notTags, files)
	}

	return nil
}

func (t *tree) checkImageTag(rep *report, image string, tags, notTags, files []string) {
	re := regexp.MustCompile(`[ ="']` + regexp.QuoteMeta(image) + `:([A-Za-z0-9][A-Za-z0-9._-]*)`)
	stray := slices.DeleteFunc(code(t.grep(re, files)), func(h hit) bool {
		return !strayTag(re, h.text, tags, notTags)
	})
	names := image + colon + strings.Join(tags, " "+image+colon)

	var bad []finding
	if len(stray) > none {
		bad = append(bad, finding{
			verdict: failed,
			left:    fmt.Sprintf("%s: a tag matches no pin (%s)", image, names),
			label:   fmt.Sprintf("image tag drift: %s (pinned %s)", image, names),
			text:    hitLines(stray),
		})
	}

	rep.check(fmt.Sprintf("%s: every tag is one of the pins (%s)", image, names), bad...)
}

// strayTag is whether line names a tag of re's image that is no pin.
func strayTag(re *regexp.Regexp, line string, tags, notTags []string) bool {
	return slices.ContainsFunc(re.FindAllStringSubmatch(line, every), func(m []string) bool {
		return !slices.Contains(tags, m[group]) && !slices.Contains(notTags, m[group])
	})
}

// pinnedDigests is each image:tag's digests, and the files pinning each one.
func pinnedDigests(pins []pin) map[string]map[string][]string {
	digests := map[string]map[string][]string{}

	for _, each := range pins {
		name := each.image + colon + each.tag
		if digests[name] == nil {
			digests[name] = map[string][]string{}
		}

		digests[name][each.digest] = append(digests[name][each.digest], each.file)
	}

	return digests
}

// checkImageDigests is what checkImageTags cannot see, having dropped the
// digests: one image:tag pinned two ways in two files.
func checkImageDigests(src *tree, rep *report) error {
	pins, err := src.pins()
	if err != nil {
		return err
	}

	digests := pinnedDigests(pins)

	var bad []finding

	for _, name := range sortedKeys(digests) {
		if len(digests[name]) > one {
			bad = append(bad, digestDrift(name, digests[name]))
		}
	}

	rep.check("every pinned image:tag agrees on one digest", bad...)

	return nil
}

func digestDrift(name string, files map[string][]string) finding {
	red := failure(name+": more than one digest pinned", "image digest drift: "+name)

	for _, digest := range sortedKeys(files) {
		for _, file := range files[digest] {
			red.text = append(red.text, digest+labelSep+file)
		}
	}

	return red
}

var (
	// a mention in a comment counts: deleting the file would strand that prose.
	stemCall = regexp.MustCompile(`_hi_dockerfile (?:"([a-z0-9-]+)"|([a-z0-9-]+))`)
	// `_hi_dockerfile "<prefix>$..."`, of which only the literal half is known.
	stemPrefix = regexp.MustCompile(`_hi_dockerfile "([a-z0-9-]*)\$`)
	stemPath   = regexp.MustCompile(`dockerfiles/([a-z0-9-]+)\.Dockerfile`)
	blankLine  = regexp.MustCompile(`^\s*(#|$)`)
)

// groupsIn is the first group of every match of re in hits.
func groupsIn(re *regexp.Regexp, hits []hit) []string {
	var out []string

	for _, h := range hits {
		for _, m := range re.FindAllStringSubmatch(h.text, every) {
			out = append(out, m[group])
		}
	}

	return out
}

// calledStems is every stem a script names through _hi_dockerfile, or a file
// outside a dockerfiles directory spells the path of, sorted, each once.
func (t *tree) calledStems(scripts []string) []string {
	var stems []string

	for _, h := range t.grep(stemCall, scripts) {
		for _, m := range stemCall.FindAllStringSubmatch(h.text, every) {
			stems = append(stems, m[group]+m[secondGroup])
		}
	}

	// one Dockerfile naming another is not a caller
	callers := t.source(func(rel string) bool { return !inDockerfiles(rel) })
	stems = append(stems, groupsIn(stemPath, t.grep(stemPath, callers))...)
	slices.Sort(stems)

	return slices.Compact(stems)
}

// stemPrefixes is the literal half of every stem a script builds.
func (t *tree) stemPrefixes(scripts []string) []string {
	return slices.DeleteFunc(groupsIn(stemPrefix, t.grep(stemPrefix, scripts)),
		func(prefix string) bool { return prefix == "" })
}

// firstWord is a file's first word that is no comment, or "nothing".
func firstWord(lines []string) string {
	for _, line := range lines {
		if fields := strings.Fields(line); len(fields) > none && !blankLine.MatchString(line) {
			return fields[first]
		}
	}

	return "nothing"
}

// checkDockerfiles holds tests/dockerfiles/ and its callers to each other: an
// orphan, or a caller naming a file that is not there, would otherwise surface
// as an image that did not build, on a machine with a container backend. The
// suites name a stem through _hi_dockerfile; docs/tapes/fixtures.sh, which
// does not source the harness, spells the path.
func checkDockerfiles(src *tree, rep *report) error {
	scripts := src.source(hasExt(".sh"))
	stems := src.calledStems(scripts)
	prefixes := src.stemPrefixes(scripts)

	for _, rel := range src.dockerfiles() {
		err := src.checkDockerfile(rep, rel, stems, prefixes)
		if err != nil {
			return err
		}
	}

	for _, stem := range stems {
		var bad []finding
		if !src.has(dockerDir + stem + dockerSuffix) {
			bad = append(bad, failure("referenced "+stem+": no such file in tests/dockerfiles/",
				dockerDir+stem+" (referenced, missing)"))
		}

		rep.check("referenced "+stem, bad...)
	}

	return nil
}

func (t *tree) checkDockerfile(rep *report, rel string, stems, prefixes []string) error {
	lines, err := t.lines(rel)
	if err != nil {
		return err
	}

	stem := strings.TrimSuffix(path.Base(rel), dockerSuffix)
	called := slices.Contains(stems, stem) ||
		slices.ContainsFunc(prefixes, func(p string) bool { return strings.HasPrefix(stem, p) })

	var bad []finding

	switch head := firstWord(lines); {
	// a fragment for a suite to assemble at build time
	case head != "FROM" && head != "ARG":
		bad = append(bad, failure(stem+": starts with "+head+", not FROM or ARG",
			dockerDir+stem+" (no FROM)"))
	case !called:
		bad = append(bad, failure(stem+": no caller references it", dockerDir+stem+" (orphaned)"))
	default:
	}

	rep.check(stem, bad...)

	return nil
}
