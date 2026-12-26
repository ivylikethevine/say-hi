package main

import (
	"errors"
	"fmt"
	"path"
	"regexp"
	"slices"
	"strings"
)

// A setting is one row of scripts/settings:
//
//	<section> | <name> | <default> | <check> | <hint> | <what it does>
type setting struct {
	name, value, check string
}

const settingsFile = "scripts/settings"

func (t *tree) settings() ([]setting, error) {
	lines, err := t.lines(settingsFile)
	if err != nil {
		return nil, err
	}
	var out []setting
	for _, line := range lines {
		if f := strings.Split(line, " | "); !strings.HasPrefix(line, "#") && len(f) > 5 {
			out = append(out, setting{f[1], f[2], f[3]})
		}
	}
	if len(out) == 0 {
		return nil, errors.New(settingsFile + " has no row")
	}
	return out, nil
}

func names(rows []setting) []string {
	var out []string
	for _, s := range rows {
		out = append(out, s.name)
	}
	return out
}

// section is the lines under a Markdown heading, to the next one whose level
// `until` matches.
func section(lines []string, heading, until string) []string {
	var out []string
	inside := false
	for _, line := range lines {
		if strings.HasPrefix(line, until) {
			inside = line == heading
		}
		if inside {
			out = append(out, line)
		}
	}
	return out
}

// matches is group 1 of every match in lines, sorted, each once.
func matches(re *regexp.Regexp, lines []string) []string {
	var out []string
	for _, line := range lines {
		for _, m := range re.FindAllStringSubmatch(line, -1) {
			out = append(out, m[1])
		}
	}
	slices.Sort(out)
	return slices.Compact(out)
}

var (
	quotedName = regexp.MustCompile("`\\$?(_HI_[A-Z0-9_]+)`")
	readName   = regexp.MustCompile(`(?:\$\{?|\$\$|set -q )(_HI_[A-Z0-9_]+)`)
	presetCell = regexp.MustCompile("^\\| *`([a-z][a-z0-9-]*)`")
	presetName = regexp.MustCompile(`^([a-z][a-z0-9-]*)\|`)
)

// checkSettingsTable: docs/SETTINGS.md's table is written from
// scripts/settings and `hi --configure` writes a line for each row, so there
// is no second roster. What is left is the rows against what the doc says
// elsewhere and what the shipped tree reads.
func checkSettingsTable(t *tree, r *report) error {
	rows, err := t.settings()
	if err != nil {
		return err
	}
	doc, err := t.lines("docs/SETTINGS.md")
	if err != nil {
		return err
	}
	// NO_COLOR has a row too, and is not hi's to hold to these
	documented := slices.DeleteFunc(names(rows), func(n string) bool { return !strings.HasPrefix(n, "_HI_") })
	slices.Sort(documented)

	var bad []finding
	for _, name := range matches(quotedName, section(doc, "### Not settings", "##")) {
		if slices.Contains(documented, name) {
			bad = append(bad, finding{
				left:  name + " has a row in scripts/settings, and a '### Not settings' entry saying it is none",
				label: "settings table: " + name + " is both a row and not a setting",
			})
		}
	}
	r.check("no row is also listed under '### Not settings'", bad...)

	// A read, not any mention: an assignment or a comment would keep a dead
	// name green. Only what a session or a connect honors counts, plus
	// scripts/update.sh, `hi --update` being the one local command with a
	// setting of its own. No retry of a miss against its stem either: every
	// _HI_DISABLE_* would ride on a sibling's read.
	read := map[string]bool{}
	for _, h := range t.grep(readName, t.under("common", "config", "hi.sh", "load.sh", "scripts/update.sh")) {
		for _, m := range readName.FindAllStringSubmatch(h.text, -1) {
			read[m[1]] = true
		}
	}
	// core.sh reads these through `eval "\${_HI_PROMPT_END_$1:-}"`, so they
	// never appear whole; excused by name, and only while the eval is there
	core, err := t.text("common/core.sh")
	if err != nil {
		return err
	}
	if strings.Contains(core, "_HI_PROMPT_END_$1") {
		for _, shell := range []string{"BASH", "ZSH", "FISH"} {
			read["_HI_PROMPT_END_"+shell] = true
		}
	}
	bad = nil
	for _, name := range documented {
		if !read[name] {
			bad = append(bad, finding{
				left:  name + " has a row but nothing in the shipped tree reads it",
				label: "settings table: " + name + " unread",
			})
		}
	}
	r.check("every row names a variable the shipped tree reads", bad...)

	// the doc keeps its presets table by hand
	inDoc := matches(presetCell, section(doc, "## Presets", "## "))
	table, err := t.array("scripts/configure.sh", "_HI_PRESETS")
	if err != nil {
		return err
	}
	inTree := matches(presetName, table)
	bad = nil
	if len(inDoc) == 0 || len(inTree) == 0 {
		bad = append(bad, finding{left: "the presets scrape came back empty", label: "settings table: presets scrape empty"})
	}
	for _, p := range inTree {
		if !slices.Contains(inDoc, p) {
			bad = append(bad, finding{
				left:  "preset '" + p + "' is in _HI_PRESETS with no row in '## Presets'",
				label: "settings table: preset " + p + " undocumented",
			})
		}
	}
	for _, p := range inDoc {
		if !slices.Contains(inTree, p) {
			bad = append(bad, finding{
				left:  "preset '" + p + "' has a row in '## Presets' but no _HI_PRESETS entry",
				label: "settings table: preset " + p + " unknown to configure.sh",
			})
		}
	}
	r.check("'## Presets' names exactly _HI_PRESETS' presets", bad...)
	return nil
}

var (
	blockLine   = regexp.MustCompile(`^(_HI_[A-Z0-9_]*)_DEFAULT=['"]?([^'"]*)['"]?$`)
	literalRead = regexp.MustCompile(`\$\{(_HI_[A-Z0-9_]+):-[^}$0][^}]*\}`)
	mirrorLine  = regexp.MustCompile(`(?m)^ttl="\$\{_HI_TARGETS_TTL:-([0-9]+)\}" cap="\$\{_HI_PROBE_TIMEOUT:-([0-9]+)\}"$`)
)

// checkSettingDefaults: core.sh's block is the one spelling of each default
// that is not 0 or unset. A row states the same value, no bash or zsh file
// reads one with a literal default of its own, and targets.sh's two, which
// cannot source the block, match it.
func checkSettingDefaults(t *tree, r *report) error {
	core, err := t.lines("common/core.sh")
	if err != nil {
		return err
	}
	rows, err := t.settings()
	if err != nil {
		return err
	}
	var block []setting
	values := map[string]string{}
	for _, line := range core {
		if m := blockLine.FindStringSubmatch(line); m != nil {
			block = append(block, setting{name: m[1], value: m[2]})
			values[m[1]] = m[2]
		}
	}
	if len(block) == 0 {
		r.check("", finding{
			left:  "common/core.sh: no _HI_*_DEFAULT block where one is expected",
			label: "defaults: common/core.sh has no block",
		})
		return nil
	}
	var bad []finding
	for _, row := range rows {
		value, ok := values[row.name]
		// a backticked cell is a value; prose points at another table
		isValue := len(row.value) > 1 && strings.HasPrefix(row.value, "`") && strings.HasSuffix(row.value, "`")
		if ok && isValue && row.value != "`"+value+"`" {
			bad = append(bad, finding{
				left:  fmt.Sprintf("%s: the block says '%s', its row %s", row.name, value, row.value),
				label: "defaults: " + row.name + " disagrees with its row",
			})
		}
	}
	r.check("every block value a row states is that row's <default>", bad...)

	known := append(names(block), names(rows)...)
	bad = nil
	for _, h := range t.grep(literalRead, t.under("common", "hi.sh", "load.sh", "scripts")) {
		if ext := path.Ext(h.file); ext != ".sh" && ext != ".zsh" || h.file == "common/targets.sh" {
			continue
		}
		for _, m := range literalRead.FindAllStringSubmatch(h.text, -1) {
			if slices.Contains(known, m[1]) {
				bad = append(bad, finding{
					left:  fmt.Sprintf("%s:%d:%s: a default of its own, not $%s_DEFAULT", h.file, h.line, m[0], m[1]),
					label: "defaults: " + m[1] + " read with a literal default",
				})
			}
		}
	}
	r.check("every such read goes through the block", bad...)

	targets, err := t.text("common/targets.sh")
	if err != nil {
		return err
	}
	bad = nil
	m := mirrorLine.FindStringSubmatch(targets)
	if m == nil {
		m = []string{"", "?", "?"}
		bad = append(bad, finding{
			left:  "common/targets.sh: no ttl/cap line where one is expected",
			label: "defaults: common/targets.sh has no mirror line",
		})
	} else if m[1] != values["_HI_TARGETS_TTL"] || m[2] != values["_HI_PROBE_TIMEOUT"] {
		bad = append(bad, finding{
			left:  fmt.Sprintf("common/targets.sh: ttl %s, cap %s - not the block's", m[1], m[2]),
			label: "defaults: common/targets.sh drifted",
		})
	}
	r.check(fmt.Sprintf("common/targets.sh: ttl %s, cap %s, as the block says", m[1], m[2]), bad...)
	return nil
}

// excusedFlags are on by default and spelled _HI_DISABLE_*, and flags all the
// same: they ride to targets or shape a connect, which _HI_DISABLE_LOCAL has
// to leave alone.
var excusedFlags = []string{
	"_HI_DISABLE_LEAD_SPACE", "_HI_DISABLE_RIGHT_EDGE", "_HI_DISABLE_KEEP", "_HI_DISABLE_CONTROLMASTER",
}

// checkSettingChecks: hi --doctor and hi --configure judge a value by its
// row's <check>, so it is one scripts/lib.sh's _hi_setting_check knows. The
// toggles are the disables core.sh's _HI_TOGGLES defaults and
// _HI_DISABLE_LOCAL gates. And a name states its polarity (CONTRIBUTING's
// _What 1.x will not break_): a 1 that turns off a default is _HI_DISABLE_*,
// a 1 that turns on an opt-in a positive name.
func checkSettingChecks(t *tree, r *report) error {
	rows, err := t.settings()
	if err != nil {
		return err
	}
	list, err := t.scalar("scripts/lib.sh", "_HI_SETTING_CHECKS")
	if err != nil {
		return err
	}
	kinds := strings.Fields(list)
	if len(kinds) == 0 {
		return errors.New("scripts/lib.sh has no $_HI_SETTING_CHECKS")
	}
	var unknown, polar []finding
	var toggles []string
	for _, row := range rows {
		// number:40 is the kind `number:` and its floor
		kind, _, _ := strings.Cut(row.check, ":")
		if !slices.Contains(kinds, row.check) && !slices.ContainsFunc(kinds, func(k string) bool { return strings.HasPrefix(k, kind+":") }) {
			unknown = append(unknown, finding{
				left:  fmt.Sprintf("%s: <check> '%s' is none of %s", row.name, row.check, list),
				label: "checks: " + row.name + " has an unknown <check>",
			})
		}
		why := ""
		disables := strings.Contains(row.name, "_DISABLE_")
		switch {
		case row.check == "toggle":
			toggles = append(toggles, row.name)
			if !disables {
				why = "a toggle turns off a default-on feature, so its name is _HI_DISABLE_*"
			}
		case row.check == "flag" && disables && !slices.Contains(excusedFlags, row.name):
			why = "a flag turns on an opt-in, so its name is positive; a default-on setting is a toggle, or excused by name"
		}
		if why != "" {
			polar = append(polar, finding{
				left:  row.name + ": " + why,
				label: "checks: " + row.name + " is a " + row.check + " named against its polarity",
			})
		}
	}
	r.check("every row's <check> is a kind _hi_setting_check knows", unknown...)

	core, err := t.array("common/core.sh", "_HI_TOGGLES")
	if err != nil {
		return err
	}
	// not a setting: load.sh's own word for a session on a target
	core = slices.DeleteFunc(core, func(n string) bool { return n == "_HI_REMOTE_SESSION" })
	slices.Sort(core)
	slices.Sort(toggles)
	var bad []finding
	if !slices.Equal(core, toggles) {
		bad = append(bad, finding{
			left:  "core.sh's _HI_TOGGLES is not the rows of check toggle",
			label: "checks: _HI_TOGGLES is not the toggle rows",
			text:  []string{"rows:        " + strings.Join(toggles, " "), "_HI_TOGGLES: " + strings.Join(core, " ")},
		})
	}
	r.check("_HI_TOGGLES is the rows whose check is toggle", bad...)
	r.check("every toggle is _HI_DISABLE_*, and no flag is but the excused", polar...)
	return nil
}
