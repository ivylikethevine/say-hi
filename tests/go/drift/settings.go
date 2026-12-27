package main

import (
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

const (
	settingsFile = "scripts/settings"
	settingsDoc  = "docs/SETTINGS.md"
	// settingPrefix starts every name of hi's own.
	settingPrefix = "_HI_"
	// cellSep parts a row's settingCells cells; cellName, cellDefault and
	// cellCheck are the ones read.
	cellSep      = " | "
	settingCells = 6
	cellName     = 1
	cellDefault  = 2
	cellCheck    = 3
	// backtick quotes a cell that is a value.
	backtick = "`"
	// toggleCheck is the <check> of a disable that _HI_DISABLE_LOCAL gates.
	toggleCheck = "toggle"
)

func (t *tree) settings() ([]setting, error) {
	lines, err := t.lines(settingsFile)
	if err != nil {
		return nil, err
	}

	var out []setting

	for _, line := range lines {
		cells := strings.Split(line, cellSep)
		if !strings.HasPrefix(line, "#") && len(cells) >= settingCells {
			out = append(out, setting{cells[cellName], cells[cellDefault], cells[cellCheck]})
		}
	}

	if len(out) == none {
		return nil, missingError{settingsFile, "row"}
	}

	return out, nil
}

func names(rows []setting) []string {
	out := make([]string, none, len(rows))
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
		for _, m := range re.FindAllStringSubmatch(line, every) {
			out = append(out, m[group])
		}
	}

	slices.Sort(out)

	return slices.Compact(out)
}

// missingFrom is each of these that others lacks.
func missingFrom(these, others []string) []string {
	return slices.DeleteFunc(slices.Clone(these), func(name string) bool {
		return slices.Contains(others, name)
	})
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
func checkSettingsTable(src *tree, rep *report) error {
	rows, err := src.settings()
	if err != nil {
		return err
	}

	doc, err := src.lines(settingsDoc)
	if err != nil {
		return err
	}

	// NO_COLOR has a row too, and is not hi's to hold to these
	documented := slices.DeleteFunc(names(rows), func(name string) bool {
		return !strings.HasPrefix(name, settingPrefix)
	})
	slices.Sort(documented)
	rep.check("no row is also listed under '### Not settings'", notSettings(doc, documented)...)

	read, err := src.settingReads()
	if err != nil {
		return err
	}

	rep.check("every row names a variable the shipped tree reads", unread(documented, read)...)

	presets, err := src.presetDrift(doc)
	if err != nil {
		return err
	}

	rep.check("'## Presets' names exactly _HI_PRESETS' presets", presets...)

	return nil
}

func notSettings(doc, documented []string) []finding {
	var bad []finding

	for _, name := range matches(quotedName, section(doc, "### Not settings", "##")) {
		if slices.Contains(documented, name) {
			bad = append(bad, failure(
				name+" has a row in scripts/settings, "+
					"and a '### Not settings' entry saying it is none",
				"settings table: "+name+" is both a row and not a setting"))
		}
	}

	return bad
}

// settingReads is every _HI_* name the shipped tree reads. A read, not any
// mention: an assignment or a comment would keep a dead name green. Only
// what a session or a connect honors counts, plus scripts/update.sh, `hi
// --update` being the one local command with a setting of its own. No retry
// of a miss against its stem either: every _HI_DISABLE_* would ride on a
// sibling's read.
func (t *tree) settingReads() (map[string]bool, error) {
	read := map[string]bool{}
	files := t.under("common", "config", "hi.sh", "load.sh", "scripts/update.sh")

	for _, name := range groupsIn(readName, t.grep(readName, files)) {
		read[name] = true
	}

	// core.sh reads these through `eval "\${_HI_PROMPT_END_$1:-}"`, so they
	// never appear whole; excused by name, and only while the eval is there
	core, err := t.text(coreFile)
	if err != nil {
		return nil, err
	}

	if strings.Contains(core, "_HI_PROMPT_END_$1") {
		for _, shell := range []string{"BASH", "ZSH", "FISH"} {
			read["_HI_PROMPT_END_"+shell] = true
		}
	}

	return read, nil
}

func unread(documented []string, read map[string]bool) []finding {
	var bad []finding

	for _, name := range documented {
		if !read[name] {
			bad = append(bad, failure(name+" has a row but nothing in the shipped tree reads it",
				"settings table: "+name+" unread"))
		}
	}

	return bad
}

// presetDrift holds the doc's presets table, which it keeps by hand, to
// configure.sh's _HI_PRESETS.
func (t *tree) presetDrift(doc []string) ([]finding, error) {
	inDoc := matches(presetCell, section(doc, "## Presets", "## "))

	table, err := t.array("scripts/configure.sh", "_HI_PRESETS")
	if err != nil {
		return nil, err
	}

	inTree := matches(presetName, table)

	var bad []finding
	if len(inDoc) == none || len(inTree) == none {
		bad = append(bad, failure("the presets scrape came back empty",
			"settings table: presets scrape empty"))
	}

	for _, name := range missingFrom(inTree, inDoc) {
		bad = append(bad, failure("preset '"+name+"' is in _HI_PRESETS with no row in '## Presets'",
			"settings table: preset "+name+" undocumented"))
	}

	for _, name := range missingFrom(inDoc, inTree) {
		bad = append(bad, failure(
			"preset '"+name+"' has a row in '## Presets' but no _HI_PRESETS entry",
			"settings table: preset "+name+" unknown to configure.sh"))
	}

	return bad, nil
}

var (
	blockLine   = regexp.MustCompile(`^(_HI_[A-Z0-9_]*)_DEFAULT=['"]?([^'"]*)['"]?$`)
	literalRead = regexp.MustCompile(`\$\{(_HI_[A-Z0-9_]+):-[^}$0][^}]*\}`)
	mirrorLine  = regexp.MustCompile(
		`(?m)^ttl="\$\{_HI_TARGETS_TTL:-([0-9]+)\}" cap="\$\{_HI_PROBE_TIMEOUT:-([0-9]+)\}"$`)
)

// checkSettingDefaults: core.sh's block is the one spelling of each default
// that is not 0 or unset. A row states the same value, no bash or zsh file
// reads one with a literal default of its own, and targets.sh's two, which
// cannot source the block, match it.
func checkSettingDefaults(src *tree, rep *report) error {
	core, err := src.lines(coreFile)
	if err != nil {
		return err
	}

	rows, err := src.settings()
	if err != nil {
		return err
	}

	block := defaultsBlock(core)
	if len(block) == none {
		rep.check("", failure("common/core.sh: no _HI_*_DEFAULT block where one is expected",
			"defaults: common/core.sh has no block"))

		return nil
	}

	values := valuesOf(block)
	rep.check("every block value a row states is that row's <default>", rowDrift(rows, values)...)

	known := slices.Concat(names(block), names(rows))
	rep.check("every such read goes through the block", src.literalDefaults(known)...)

	targets, err := src.text(targetsFile)
	if err != nil {
		return err
	}

	row, bad := mirrorDrift(targets, values)
	rep.check(row, bad...)

	return nil
}

func defaultsBlock(core []string) []setting {
	var block []setting

	for _, line := range core {
		if m := blockLine.FindStringSubmatch(line); m != nil {
			block = append(block, setting{name: m[group], value: m[secondGroup], check: ""})
		}
	}

	return block
}

func valuesOf(block []setting) map[string]string {
	values := map[string]string{}
	for _, s := range block {
		values[s.name] = s.value
	}

	return values
}

// isValue is a backticked cell, which is a value; prose points at another
// table.
func isValue(cell string) bool {
	return len(cell) > one && strings.HasPrefix(cell, backtick) && strings.HasSuffix(cell, backtick)
}

func rowDrift(rows []setting, values map[string]string) []finding {
	var bad []finding

	for _, row := range rows {
		value, ok := values[row.name]
		if ok && isValue(row.value) && row.value != backtick+value+backtick {
			bad = append(bad, failure(
				fmt.Sprintf("%s: the block says '%s', its row %s", row.name, value, row.value),
				"defaults: "+row.name+" disagrees with its row"))
		}
	}

	return bad
}

// literalDefaults is a finding for each read of a known name, in a bash or
// zsh file, with a literal default of its own.
func (t *tree) literalDefaults(known []string) []finding {
	var bad []finding

	for _, h := range t.grep(literalRead, t.under("common", "hi.sh", "load.sh", "scripts")) {
		if ext := path.Ext(h.file); ext != shellExt && ext != ".zsh" || h.file == targetsFile {
			continue
		}

		bad = append(bad, ownDefaults(h, known)...)
	}

	return bad
}

func ownDefaults(read hit, known []string) []finding {
	var bad []finding

	for _, m := range literalRead.FindAllStringSubmatch(read.text, every) {
		if slices.Contains(known, m[group]) {
			bad = append(bad, failure(
				fmt.Sprintf("%s:%d:%s: a default of its own, not $%s_DEFAULT",
					read.file, read.line, m[first], m[group]),
				"defaults: "+m[group]+" read with a literal default"))
		}
	}

	return bad
}

// mirrorDrift is targets.sh's row, which holds its ttl and cap line to the
// block's two values, and its finding if they differ.
func mirrorDrift(targets string, values map[string]string) (string, []finding) {
	ttl, limit := "?", "?"

	mirror := mirrorLine.FindStringSubmatch(targets)
	if mirror != nil {
		ttl, limit = mirror[group], mirror[secondGroup]
	}

	row := fmt.Sprintf("common/targets.sh: ttl %s, cap %s, as the block says", ttl, limit)

	switch {
	case mirror == nil:
		return row, []finding{failure("common/targets.sh: no ttl/cap line where one is expected",
			"defaults: common/targets.sh has no mirror line")}
	case ttl != values["_HI_TARGETS_TTL"] || limit != values["_HI_PROBE_TIMEOUT"]:
		return row, []finding{failure(
			fmt.Sprintf("common/targets.sh: ttl %s, cap %s - not the block's", ttl, limit),
			"defaults: common/targets.sh drifted")}
	default:
		return row, nil
	}
}

// excusedFlags are on by default and spelled _HI_DISABLE_*, and flags all the
// same: they ride to targets or shape a connect, which _HI_DISABLE_LOCAL has
// to leave alone.
func excusedFlags() []string {
	return []string{
		"_HI_DISABLE_LEAD_SPACE",
		"_HI_DISABLE_RIGHT_EDGE",
		"_HI_DISABLE_KEEP",
		"_HI_DISABLE_CONTROLMASTER",
	}
}

// knownCheck is a <check> _hi_setting_check knows: one of kinds, or a kind
// with its argument (number:40 is the kind `number:` and its floor).
func knownCheck(kinds []string, cell string) bool {
	kind, _, _ := strings.Cut(cell, colon)

	withArgument := func(known string) bool { return strings.HasPrefix(known, kind+colon) }

	return slices.Contains(kinds, cell) || slices.ContainsFunc(kinds, withArgument)
}

// polarity is why a row's name is against its polarity, or "".
func polarity(row setting) string {
	disables := strings.Contains(row.name, "_DISABLE_")

	switch {
	case row.check == toggleCheck && !disables:
		return "a toggle turns off a default-on feature, so its name is _HI_DISABLE_*"
	case row.check == "flag" && disables && !slices.Contains(excusedFlags(), row.name):
		return "a flag turns on an opt-in, so its name is positive; " +
			"a default-on setting is a toggle, or excused by name"
	default:
		return ""
	}
}

// A checkScan is the rows read for checkSettingChecks: the unknown checks,
// the names against their polarity, and the toggles.
type checkScan struct {
	unknown, polar []finding
	toggles        []string
}

func scanChecks(rows []setting, kinds []string, list string) checkScan {
	scan := checkScan{unknown: nil, polar: nil, toggles: nil}

	for _, row := range rows {
		if !knownCheck(kinds, row.check) {
			scan.unknown = append(scan.unknown, failure(
				fmt.Sprintf("%s: <check> '%s' is none of %s", row.name, row.check, list),
				"checks: "+row.name+" has an unknown <check>"))
		}

		if why := polarity(row); why != "" {
			scan.polar = append(scan.polar, failure(row.name+labelSep+why,
				"checks: "+row.name+" is a "+row.check+" named against its polarity"))
		}

		if row.check == toggleCheck {
			scan.toggles = append(scan.toggles, row.name)
		}
	}

	return scan
}

func toggleDrift(core, toggles []string) []finding {
	// not a setting: load.sh's own word for a session on a target
	listed := slices.DeleteFunc(slices.Clone(core), func(name string) bool {
		return name == "_HI_REMOTE_SESSION"
	})
	slices.Sort(listed)
	slices.Sort(toggles)

	if slices.Equal(listed, toggles) {
		return nil
	}

	return []finding{{
		verdict: failed,
		left:    "core.sh's _HI_TOGGLES is not the rows of check toggle",
		label:   "checks: _HI_TOGGLES is not the toggle rows",
		text: []string{
			"rows:        " + strings.Join(toggles, " "),
			"_HI_TOGGLES: " + strings.Join(listed, " "),
		},
	}}
}

// checkSettingChecks: hi --doctor and hi --configure judge a value by its
// row's <check>, so it is one scripts/lib.sh's _hi_setting_check knows. The
// toggles are the disables core.sh's _HI_TOGGLES defaults and
// _HI_DISABLE_LOCAL gates. And a name states its polarity (CONTRIBUTING's
// _What 1.x will not break_): a 1 that turns off a default is _HI_DISABLE_*,
// a 1 that turns on an opt-in a positive name.
func checkSettingChecks(src *tree, rep *report) error {
	rows, err := src.settings()
	if err != nil {
		return err
	}

	list, err := src.scalar("scripts/lib.sh", "_HI_SETTING_CHECKS")
	if err != nil {
		return err
	}

	kinds := strings.Fields(list)
	if len(kinds) == none {
		return missingError{"scripts/lib.sh", "$_HI_SETTING_CHECKS"}
	}

	scan := scanChecks(rows, kinds, list)
	rep.check("every row's <check> is a kind _hi_setting_check knows", scan.unknown...)

	core, err := src.array(coreFile, "_HI_TOGGLES")
	if err != nil {
		return err
	}

	rep.check("_HI_TOGGLES is the rows whose check is toggle", toggleDrift(core, scan.toggles)...)
	rep.check("every toggle is _HI_DISABLE_*, and no flag is but the excused", scan.polar...)

	return nil
}
