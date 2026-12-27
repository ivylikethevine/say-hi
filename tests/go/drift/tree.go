package main

import (
	"fmt"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"slices"
	"strings"

	"mvdan.cc/sh/v3/syntax"
)

const (
	// slash parts a path of the tree.
	slash = "/"
	// newline ends a line.
	newline = "\n"
	// nul is the byte that marks a binary file.
	nul = "\x00"
	// hiScript is the file every say-hi tree has.
	hiScript = "hi.sh"
)

// A missingError is a file that lacks what a check reads in it.
type missingError struct {
	file, what string
}

func (e missingError) Error() string { return e.file + " has no " + e.what }

// A tree is the checkout under test, its files listed once. Every path is
// relative to the root, with forward slashes.
type tree struct {
	root   string
	files  []string
	texts  map[string]string
	parsed map[string]*syntax.File
}

// openTree lists root's files.
func openTree(root string) (*tree, error) {
	// WalkDir does not enter a root that is itself a link
	resolved, err := filepath.EvalSymlinks(root)
	if err != nil {
		return nil, fmt.Errorf("resolving %s: %w", root, err)
	}

	files, err := listFiles(resolved)
	if err != nil {
		return nil, err
	}

	checkout := &tree{
		root:   resolved,
		files:  files,
		texts:  map[string]string{},
		parsed: map[string]*syntax.File{},
	}
	if !checkout.has(hiScript) {
		return nil, fmt.Errorf("%s is no say-hi tree: %w", resolved, missingError{"it", hiScript})
	}

	return checkout, nil
}

// A lister gathers a walk's regular files, relative to its root.
type lister struct {
	root  string
	files []string
}

// listFiles is every regular file under root, sorted, less git's store and
// npm's installs, which no check reads.
func listFiles(root string) ([]string, error) {
	walk := &lister{root: root, files: nil}

	//nolint:gosec // G703: the checkout the command line names, read and never written
	err := filepath.WalkDir(root, walk.visit)
	if err != nil {
		return nil, fmt.Errorf("listing %s: %w", root, err)
	}

	slices.Sort(walk.files)

	return walk.files, nil
}

func (l *lister) visit(walked string, entry fs.DirEntry, err error) error {
	if err != nil {
		return l.unlisted(walked, entry, err)
	}

	if entry.IsDir() {
		return skipped(entry)
	}

	if entry.Type().IsRegular() {
		return l.add(walked)
	}

	return nil
}

// unlisted passes over a directory this user cannot list, which holds nothing
// of the tree, and stops the walk at any other error.
func (l *lister) unlisted(at string, entry fs.DirEntry, err error) error {
	if entry != nil && entry.IsDir() && at != l.root {
		return fs.SkipDir
	}

	return err
}

// skipped keeps the walk out of git's store and npm's installs.
func skipped(entry fs.DirEntry) error {
	if entry.Name() == ".git" || entry.Name() == "node_modules" {
		return fs.SkipDir
	}

	return nil
}

func (l *lister) add(at string) error {
	rel, err := filepath.Rel(l.root, at)
	if err != nil {
		return fmt.Errorf("listing %s: %w", at, err)
	}

	l.files = append(l.files, filepath.ToSlash(rel))

	return nil
}

func (t *tree) has(rel string) bool {
	_, ok := slices.BinarySearch(t.files, rel)

	return ok
}

// text is a file the check cannot do without.
func (t *tree) text(rel string) (string, error) {
	if s, ok := t.texts[rel]; ok {
		return s, nil
	}

	//nolint:gosec // G703: a file of the checkout, read and never written
	data, err := os.ReadFile(filepath.Join(t.root, filepath.FromSlash(rel)))
	if err != nil {
		return "", fmt.Errorf("reading %s: %w", rel, err)
	}

	t.texts[rel] = string(data)

	return t.texts[rel], nil
}

// lines is text split, with no last empty line for the final newline.
func (t *tree) lines(rel string) ([]string, error) {
	s, err := t.text(rel)
	if err != nil || s == "" {
		return nil, err
	}

	return strings.Split(strings.TrimSuffix(s, newline), newline), nil
}

// parseBash parses src as bash.
func parseBash(name, src string) (*syntax.File, error) {
	parser := syntax.NewParser(syntax.Variant(syntax.LangBash))

	file, err := parser.Parse(strings.NewReader(src), name)
	if err != nil {
		return nil, fmt.Errorf("parsing as bash: %w", err)
	}

	return file, nil
}

// bash parses a file, once.
func (t *tree) bash(rel string) (*syntax.File, error) {
	if f, ok := t.parsed[rel]; ok {
		return f, nil
	}

	s, err := t.text(rel)
	if err != nil {
		return nil, err
	}

	file, err := parseBash(rel, s)
	if err != nil {
		return nil, err
	}

	t.parsed[rel] = file

	return file, nil
}

// outputDirs are what a tool wrote into the checkout: mkpkg.sh's staged copy
// and the coverage drivers' reports, whose HTML embeds every traced source.
func outputDirs() []string {
	return []string{"dist", "coverage-report", "coverage-v2-report"}
}

// underOutput is whether rel lies under an output directory.
func underOutput(rel string) bool {
	for dir := range strings.SplitSeq(path.Dir(rel), slash) {
		if slices.Contains(outputDirs(), dir) {
			return true
		}
	}

	return false
}

// below is whether rel lies under dir.
func below(rel, dir string) bool { return strings.HasPrefix(rel, dir+slash) }

// source lists the files under no output directory that keep passes.
func (t *tree) source(keep func(string) bool) []string {
	return t.list(func(rel string) bool { return !underOutput(rel) && keep(rel) })
}

// swept is tests/lib/lint.sh's _hi_lint_find: the files a lint holds to the
// gate, so neither agent config nor tests/scratch/'s one-off scripts.
func (t *tree) swept(exts ...string) []string {
	left := append([]string{".claude", "tests/scratch"}, outputDirs()...)

	return t.list(func(rel string) bool {
		inside := slices.ContainsFunc(left, func(dir string) bool { return below(rel, dir) })

		return !inside && slices.Contains(exts, path.Ext(rel))
	})
}

// under lists the files below any of the paths, or that are one of them.
func (t *tree) under(paths ...string) []string {
	return t.list(func(rel string) bool {
		return slices.ContainsFunc(paths, func(p string) bool { return rel == p || below(rel, p) })
	})
}

func (t *tree) list(keep func(string) bool) []string {
	var out []string

	for _, rel := range t.files {
		if keep(rel) {
			out = append(out, rel)
		}
	}

	return out
}

func hasExt(exts ...string) func(string) bool {
	return func(rel string) bool { return slices.Contains(exts, path.Ext(rel)) }
}

// A hit is one line of a file.
type hit struct {
	file string
	line int
	text string
}

func (h hit) String() string { return fmt.Sprintf("%s:%d:%s", h.file, h.line, h.text) }

// comment is a line that is nothing else, in every dialect of the tree.
func (h hit) comment() bool { return strings.HasPrefix(strings.TrimSpace(h.text), "#") }

func hitLines(hits []hit) []string {
	out := make([]string, none, len(hits))
	for _, h := range hits {
		out = append(out, h.String())
	}

	return out
}

// grep is the lines of files that re matches. Like grep over a whole tree, it
// passes over a binary file and one it cannot read.
func (t *tree) grep(re *regexp.Regexp, files []string) []hit {
	hits := make([]hit, none, len(files))
	for _, rel := range files {
		hits = append(hits, t.grepFile(re, rel)...)
	}

	return hits
}

func (t *tree) grepFile(pattern *regexp.Regexp, rel string) []hit {
	text, err := t.text(rel)
	if err != nil || strings.Contains(text, nul) {
		return nil
	}

	var hits []hit

	for idx, line := range strings.Split(text, newline) {
		if pattern.MatchString(line) {
			hits = append(hits, hit{rel, idx + one, line})
		}
	}

	return hits
}

// code is hits less the comments: half of what the sweeps look for is named
// in a note saying why it is not used.
func code(hits []hit) []hit {
	return slices.DeleteFunc(hits, hit.comment)
}
