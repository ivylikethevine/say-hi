package main

import (
	"fmt"
	"path"
	"regexp"
	"slices"
	"strings"
)

const (
	glossary = "docs/GLOSSARY.md"
	markdown = ".md"
	// dot starts a dot-path, and parent climbs a directory.
	dot    = "."
	parent = ".."
	// liquidOpen opens a Liquid expression.
	liquidOpen = "{{"
	// tldrCap is how many examples tldr-pages takes a page.
	tldrCap = 8
)

var (
	glossaryEntry = regexp.MustCompile(`^## (HI\.\d{2})`)
	// put together, or this line would be a tag itself.
	glossaryTag = regexp.MustCompile("GLOSSARY" + `: (.*)`)
)

// checkGlossaryTags holds the tags to naming a real `## HI.NN` heading, and
// each entry to having a tag. A tag is one code with optional prose after it,
// or two joined with ` + `; the code is matched and not the title. It is
// looked for anywhere on a line, since half of them are mid-sentence, so one
// wrapped onto a second line is invisible: keep the code beside its marker.
// Markdown is left out, the docs being about the convention.
func checkGlossaryTags(src *tree, rep *report) error {
	lines, err := src.lines(glossary)
	if err != nil {
		return err
	}

	codes := matches(glossaryEntry, lines)
	notMarkdown := func(rel string) bool { return path.Ext(rel) != markdown }
	tags := src.grep(glossaryTag, src.source(notMarkdown))
	rep.check("every tag names a real entry", unknownCodes(tags, codes)...)
	rep.check("every entry is referenced", unreferenced(codes, tags)...)

	return nil
}

// coded is whether part starts with one of codes.
func coded(part string, codes []string) bool {
	return slices.ContainsFunc(codes, func(c string) bool { return strings.HasPrefix(part, c) })
}

func unknownCodes(tags []hit, codes []string) []finding {
	var bad []finding

	for _, tag := range tags {
		parts := glossaryTag.FindStringSubmatch(tag.text)[group]
		for part := range strings.SplitSeq(parts, " + ") {
			if !coded(part, codes) {
				left := fmt.Sprintf("unknown code in %s:%d: %s", tag.file, tag.line, part)
				bad = append(bad, failure(left, "GLOSSARY tag: "+part))
			}
		}
	}

	return bad
}

func unreferenced(codes []string, tags []hit) []finding {
	var bad []finding

	for _, entry := range codes {
		if !slices.ContainsFunc(tags, func(h hit) bool { return strings.Contains(h.text, entry) }) {
			bad = append(bad, failure(entry+" is defined but nothing references it",
				"GLOSSARY entry: "+entry+" unreferenced"))
		}
	}

	return bad
}

// jekyll is what Jekyll keeps off the site: _config.yml's exclude: block, a
// directory or a file an item. gifs is whether pages.yml copies the demo
// GIFs back in.
type jekyll struct {
	dirs, files []string
	gifs        bool
}

var excludeItem = regexp.MustCompile(`^ *- *(.*)$`)

func (t *tree) jekyll() (jekyll, error) {
	site := jekyll{dirs: nil, files: nil, gifs: false}

	lines, err := t.lines("_config.yml")
	if err != nil {
		return site, err
	}

	for _, item := range excludes(lines) {
		if strings.HasSuffix(item, slash) {
			site.dirs = append(site.dirs, item)
		} else {
			site.files = append(site.files, item)
		}
	}

	return site, nil
}

// excludes is the items of _config.yml's exclude: block.
func excludes(lines []string) []string {
	var out []string

	inside := false

	for _, line := range lines {
		switch {
		case strings.HasPrefix(line, "exclude:"):
			inside = true
		case startsKey(line):
			inside = false
		case inside:
			out = append(out, excludeOf(line)...)
		default:
		}
	}

	return out
}

// startsKey is a line that opens a top-level key.
func startsKey(line string) bool {
	return line != "" && (isLower(line[first]) || line[first] >= 'A' && line[first] <= 'Z')
}

func excludeOf(line string) []string {
	if m := excludeItem.FindStringSubmatch(line); len(m) > group && m[group] != "" {
		return []string{m[group]}
	}

	return nil
}

// drops says what keeps rel off the site, or "". Every dot-path at the root
// is Jekyll's own exclusion.
func (j jekyll) drops(rel string) string {
	if slices.Contains(j.files, rel) {
		return "points at " + rel + ", excluded in _config.yml"
	}

	for _, d := range j.dirs {
		if strings.HasPrefix(rel+slash, d) {
			return "points under " + d + ", excluded in _config.yml"
		}
	}

	return ""
}

// pages is the Markdown Jekyll turns into a page.
func (t *tree) pages(j jekyll) []string {
	return slices.DeleteFunc(t.swept(markdown), func(rel string) bool {
		return strings.HasPrefix(rel, dot) || j.drops(rel) != ""
	})
}

// checkLiquid: Jekyll runs Liquid over a page's raw text before Markdown, so
// a GitHub Actions expression in a fenced block gets no shelter from the
// fence, and raises in CI alone. A doc that shows one wraps it in {% raw %}
// and {% endraw %}, each in an HTML comment, or stays off the site as
// docs/tldr.md does, whose braces are tldr-pages' own syntax.
func checkLiquid(src *tree, rep *report) error {
	site, err := src.jekyll()
	if err != nil {
		return err
	}

	clean := true

	for _, rel := range src.pages(site) {
		lines, err := src.lines(rel)
		if err != nil {
			return err
		}

		bad := liquid(rel, lines)
		rep.check("", bad...)
		clean = clean && len(bad) == none
	}

	if clean {
		rep.ok("every page's Liquid is balanced")
	}

	return nil
}

func liquid(rel string, lines []string) []finding {
	var bad []finding

	raw := false

	for idx, line := range lines {
		switch {
		case strings.Contains(line, "{% raw %}"):
			raw = true
		case strings.Contains(line, "{% endraw %}"):
			raw = false
		case !raw && (strings.Contains(line, liquidOpen) || strings.Contains(line, "{%")):
			bad = append(bad, failure(
				fmt.Sprintf("%s:%d has {{ or {%% outside {%% raw %%}", rel, idx+one),
				fmt.Sprintf("liquid docs: %s:%d", rel, idx+one)))
		default:
		}
	}

	if raw {
		bad = append(bad, failure(rel+" ends inside an unclosed {% raw %}",
			"liquid docs: "+rel+" unclosed {% raw %}"))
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

	for idx, line := range lines {
		if fence.MatchString(line) {
			fenced = !fenced

			continue
		}

		if !fenced {
			out = append(out, linksIn(idx+one, line)...)
		}
	}

	return out
}

// linksIn is links over one line, line number lineNo.
func linksIn(lineNo int, line string) []link {
	var out []link

	bare := codeSpan.ReplaceAllString(line, "")

	for _, re := range []*regexp.Regexp{refLink, inlineLink, htmlLink} {
		for _, m := range re.FindAllStringSubmatch(bare, every) {
			target := linkEnd.ReplaceAllString(strings.TrimPrefix(m[group], "<"), "")
			if relative(target) {
				out = append(out, link{lineNo, target})
			}
		}
	}

	return out
}

// relative is a link target that names a path relative to its page.
func relative(target string) bool {
	return target != "" && !strings.HasPrefix(target, slash) && !strings.Contains(target, colon) &&
		!strings.Contains(target, liquidOpen)
}

func isDotPath(seg string) bool {
	return strings.HasPrefix(seg, dot) && seg != dot && seg != parent
}

// isDemoGIF is a GIF of the demo tapes, which pages.yml can copy in.
func isDemoGIF(norm string) bool {
	gif, err := path.Match("docs/tapes/*.gif", norm)

	return err == nil && gif
}

// offSite says why target, linked from a page in dir, is not on the site, or
// "".
func (j jekyll) offSite(dir, target string) string {
	norm := path.Join(dir, target)

	switch {
	case norm == parent || strings.HasPrefix(norm, parent+slash):
		return "climbs out of the repository"
	case slices.ContainsFunc(strings.Split(target, slash), isDotPath):
		return "points into a dot-path Jekyll never publishes"
	case j.gifs && isDemoGIF(norm):
		return ""
	default:
		return j.drops(norm)
	}
}

// offLinks is a finding for each relative link of a page that leaves the site.
func (j jekyll) offLinks(rel string, lines []string) []finding {
	var bad []finding

	for _, each := range links(lines) {
		why := j.offSite(path.Dir(rel), each.target)
		if why != "" {
			left := fmt.Sprintf("%s:%d: %s %s - use a github.com URL",
				rel, each.line, each.target, why)
			bad = append(bad, failure(left, fmt.Sprintf("site links: %s:%d", rel, each.line)))
		}
	}

	return bad
}

// checkSiteLinks: a relative link on a page of the site has to land on one.
// Jekyll drops every dot-path and what _config.yml excludes, so a link into
// those renders on GitHub and 404s on Pages; docs/CONTRIBUTING.md has them
// spelled as github.com URLs. Whether the target exists is lychee's check, in
// ci.yml. The one way back onto the site is pages.yml's overlay, which copies
// docs/tapes/*.gif in after Jekyll runs.
func checkSiteLinks(src *tree, rep *report) error {
	site, err := src.jekyll()
	if err != nil {
		return err
	}

	workflow, err := src.text(".github/workflows/pages.yml")
	if err != nil {
		return err
	}

	site.gifs = strings.Contains(workflow, ".gif _site/docs/tapes/")
	clean := true

	for _, rel := range src.pages(site) {
		lines, err := src.lines(rel)
		if err != nil {
			return err
		}

		bad := site.offLinks(rel, lines)
		rep.check("", bad...)
		clean = clean && len(bad) == none
	}

	if clean {
		rep.ok("every site page's relative links stay on the site")
	}

	return nil
}

var tldrCommand = regexp.MustCompile("^`hi (--[a-z-]*)")

func countExamples(page []string) int {
	var examples int

	for _, line := range page {
		if strings.HasPrefix(line, "- ") {
			examples++
		}
	}

	return examples
}

// checkTldr holds the tldr-pages draft to flags that exist and to upstream's
// cap. Only a command's first word counts: --json and the like are arguments.
func checkTldr(src *tree, rep *report) error {
	page, err := src.lines("docs/tldr.md")
	if err != nil {
		return err
	}

	flags, err := src.text("common/flags")
	if err != nil {
		return err
	}

	var bad []finding

	for _, flag := range matches(tldrCommand, page) {
		if strings.Contains(newline+flags, newline+flag+bar) {
			rep.ok(flag)
		} else {
			bad = append(bad, failure(flag+" is not a common/flags row", "docs/tldr.md: "+flag))
		}
	}

	rep.check("", bad...)

	examples := countExamples(page)
	bad = nil

	if examples > tldrCap {
		bad = append(bad, failure(
			fmt.Sprintf("%d examples, over tldr-pages' cap of %d", examples, tldrCap),
			fmt.Sprintf("docs/tldr.md: %d examples", examples)))
	}

	rep.check(fmt.Sprintf("%d examples (tldr-pages allows %d)", examples, tldrCap), bad...)

	return nil
}
