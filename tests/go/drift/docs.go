package main

import (
	"fmt"
	"path"
	"regexp"
	"slices"
	"strings"
)

const glossary = "docs/GLOSSARY.md"

var (
	glossaryEntry = regexp.MustCompile(`^## (HI\.[0-9][0-9])`)
	// put together, or this line would be a tag itself
	glossaryTag = regexp.MustCompile("GLOSSARY" + `: (.*)`)
)

// checkGlossaryTags holds the tags to naming a real `## HI.NN` heading, and
// each entry to having a tag. A tag is one code with optional prose after it,
// or two joined with ` + `; the code is matched and not the title. It is
// looked for anywhere on a line, since half of them are mid-sentence, so one
// wrapped onto a second line is invisible: keep the code beside its marker.
// Markdown is left out, the docs being about the convention.
func checkGlossaryTags(t *tree, r *report) error {
	lines, err := t.lines(glossary)
	if err != nil {
		return err
	}
	codes := matches(glossaryEntry, lines)
	tags := t.grep(glossaryTag, t.source(func(rel string) bool { return path.Ext(rel) != ".md" }))
	var bad []finding
	for _, h := range tags {
		for _, part := range strings.Split(glossaryTag.FindStringSubmatch(h.text)[1], " + ") {
			if !slices.ContainsFunc(codes, func(c string) bool { return strings.HasPrefix(part, c) }) {
				bad = append(bad, finding{
					left:  fmt.Sprintf("unknown code in %s:%d: %s", h.file, h.line, part),
					label: "GLOSSARY tag: " + part,
				})
			}
		}
	}
	r.check("every tag names a real entry", bad...)

	bad = nil
	for _, code := range codes {
		if !slices.ContainsFunc(tags, func(h hit) bool { return strings.Contains(h.text, code) }) {
			bad = append(bad, finding{
				left:  code + " is defined but nothing references it",
				label: "GLOSSARY entry: " + code + " unreferenced",
			})
		}
	}
	r.check("every entry is referenced", bad...)
	return nil
}

// jekyll is what _config.yml's exclude: block keeps off the site.
type jekyll struct {
	dirs, files []string
}

var excludeItem = regexp.MustCompile(`^ *- *(.*)$`)

func (t *tree) jekyll() (jekyll, error) {
	var j jekyll
	lines, err := t.lines("_config.yml")
	if err != nil {
		return j, err
	}
	inside := false
	for _, line := range lines {
		switch {
		case strings.HasPrefix(line, "exclude:"):
			inside = true
		case line != "" && (line[0] >= 'a' && line[0] <= 'z' || line[0] >= 'A' && line[0] <= 'Z'):
			inside = false
		case inside:
			if m := excludeItem.FindStringSubmatch(line); m == nil || m[1] == "" {
				continue
			} else if strings.HasSuffix(m[1], "/") {
				j.dirs = append(j.dirs, m[1])
			} else {
				j.files = append(j.files, m[1])
			}
		}
	}
	return j, nil
}

// drops says what keeps rel off the site, or "". Every dot-path at the root
// is Jekyll's own exclusion.
func (j jekyll) drops(rel string) string {
	if slices.Contains(j.files, rel) {
		return "points at " + rel + ", excluded in _config.yml"
	}
	for _, d := range j.dirs {
		if strings.HasPrefix(rel+"/", d) {
			return "points under " + d + ", excluded in _config.yml"
		}
	}
	return ""
}

// pages is the Markdown Jekyll turns into a page.
func (t *tree) pages(j jekyll) []string {
	return slices.DeleteFunc(t.swept(".md"), func(rel string) bool {
		return strings.HasPrefix(rel, ".") || j.drops(rel) != ""
	})
}

// checkLiquid: Jekyll runs Liquid over a page's raw text before Markdown, so
// a GitHub Actions expression in a fenced block gets no shelter from the
// fence, and raises in CI alone. A doc that shows one wraps it in {% raw %}
// and {% endraw %}, each in an HTML comment, or stays off the site as
// docs/tldr.md does, whose braces are tldr-pages' own syntax.
func checkLiquid(t *tree, r *report) error {
	j, err := t.jekyll()
	if err != nil {
		return err
	}
	clean := true
	for _, rel := range t.pages(j) {
		lines, err := t.lines(rel)
		if err != nil {
			return err
		}
		bad := liquid(rel, lines)
		r.check("", bad...)
		clean = clean && len(bad) == 0
	}
	if clean {
		r.ok("every page's Liquid is balanced")
	}
	return nil
}

func liquid(rel string, lines []string) []finding {
	var bad []finding
	raw := false
	for i, line := range lines {
		switch {
		case strings.Contains(line, "{% raw %}"):
			raw = true
		case strings.Contains(line, "{% endraw %}"):
			raw = false
		case !raw && (strings.Contains(line, "{{") || strings.Contains(line, "{%")):
			bad = append(bad, finding{
				left:  fmt.Sprintf("%s:%d has {{ or {%% outside {%% raw %%}", rel, i+1),
				label: fmt.Sprintf("liquid docs: %s:%d", rel, i+1),
			})
		}
	}
	if raw {
		bad = append(bad, finding{
			left:  rel + " ends inside an unclosed {% raw %}",
			label: "liquid docs: " + rel + " unclosed {% raw %}",
		})
	}
	return bad
}

var (
	fence      = regexp.MustCompile("^[ \t]*(```|~~~)")
	codeSpan   = regexp.MustCompile("`[^`]*`")
	refLink    = regexp.MustCompile(`^ *\[[^]]+\]:[ \t]+(.*)$`)
	inlineLink = regexp.MustCompile(`\]\(([^)]*)\)`)
	htmlLink   = regexp.MustCompile(`(?:href|src)="([^"]*)"`)
	linkEnd    = regexp.MustCompile(`[> #?].*$`)
)

// A link is a page's relative target, its title and fragment cut.
type link struct {
	line   int
	target string
}

// links is every inline link, image, reference definition, and href or src
// outside code that names a path relative to the page.
func links(lines []string) []link {
	var out []link
	fenced := false
	for i, line := range lines {
		if fence.MatchString(line) {
			fenced = !fenced
			continue
		}
		if fenced {
			continue
		}
		line = codeSpan.ReplaceAllString(line, "")
		for _, re := range []*regexp.Regexp{refLink, inlineLink, htmlLink} {
			for _, m := range re.FindAllStringSubmatch(line, -1) {
				target := linkEnd.ReplaceAllString(strings.TrimPrefix(m[1], "<"), "")
				if target != "" && target[0] != '/' && !strings.Contains(target, ":") && !strings.Contains(target, "{{") {
					out = append(out, link{i + 1, target})
				}
			}
		}
	}
	return out
}

// offSite says why target, linked from a page in dir, is not on the site, or
// "". overlay is whether pages.yml still copies the demo GIFs in.
func (j jekyll) offSite(dir, target string, overlay bool) string {
	norm := path.Join(dir, target)
	if norm == ".." || strings.HasPrefix(norm, "../") {
		return "climbs out of the repository"
	}
	for _, seg := range strings.Split(target, "/") {
		if strings.HasPrefix(seg, ".") && seg != "." && seg != ".." {
			return "points into a dot-path Jekyll never publishes"
		}
	}
	if gif, _ := path.Match("docs/tapes/*.gif", norm); gif && overlay {
		return ""
	}
	return j.drops(norm)
}

// checkSiteLinks: a relative link on a page of the site has to land on one.
// Jekyll drops every dot-path and what _config.yml excludes, so a link into
// those renders on GitHub and 404s on Pages; docs/CONTRIBUTING.md has them
// spelled as github.com URLs. Whether the target exists is lychee's check, in
// ci.yml. The one way back onto the site is pages.yml's overlay, which copies
// docs/tapes/*.gif in after Jekyll runs.
func checkSiteLinks(t *tree, r *report) error {
	j, err := t.jekyll()
	if err != nil {
		return err
	}
	workflow, err := t.text(".github/workflows/pages.yml")
	if err != nil {
		return err
	}
	overlay := strings.Contains(workflow, ".gif _site/docs/tapes/")
	clean := true
	for _, rel := range t.pages(j) {
		lines, err := t.lines(rel)
		if err != nil {
			return err
		}
		var bad []finding
		for _, l := range links(lines) {
			if why := j.offSite(path.Dir(rel), l.target, overlay); why != "" {
				bad = append(bad, finding{
					left:  fmt.Sprintf("%s:%d: %s %s - use a github.com URL", rel, l.line, l.target, why),
					label: fmt.Sprintf("site links: %s:%d", rel, l.line),
				})
			}
		}
		r.check("", bad...)
		clean = clean && len(bad) == 0
	}
	if clean {
		r.ok("every site page's relative links stay on the site")
	}
	return nil
}

var tldrCommand = regexp.MustCompile("^`hi (--[a-z-]*)")

// tldrCap is how many examples tldr-pages takes a page.
const tldrCap = 8

// checkTldr holds the tldr-pages draft to flags that exist and to upstream's
// cap. Only a command's first word counts: --json and the like are arguments.
func checkTldr(t *tree, r *report) error {
	page, err := t.lines("docs/tldr.md")
	if err != nil {
		return err
	}
	flags, err := t.text("common/flags")
	if err != nil {
		return err
	}
	var bad []finding
	for _, flag := range matches(tldrCommand, page) {
		if strings.Contains("\n"+flags, "\n"+flag+"|") {
			r.ok(flag)
		} else {
			bad = append(bad, finding{left: flag + " is not a common/flags row", label: "docs/tldr.md: " + flag})
		}
	}
	r.check("", bad...)
	examples := 0
	for _, line := range page {
		if strings.HasPrefix(line, "- ") {
			examples++
		}
	}
	bad = nil
	if examples > tldrCap {
		bad = append(bad, finding{
			left:  fmt.Sprintf("%d examples, over tldr-pages' cap of %d", examples, tldrCap),
			label: fmt.Sprintf("docs/tldr.md: %d examples", examples),
		})
	}
	r.check(fmt.Sprintf("%d examples (tldr-pages allows %d)", examples, tldrCap), bad...)
	return nil
}
