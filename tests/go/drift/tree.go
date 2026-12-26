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

// A tree is the checkout under test, its files listed once. Every path is
// relative to the root, with forward slashes.
type tree struct {
	root   string
	files  []string
	texts  map[string]string
	parsed map[string]*syntax.File
}

// openTree lists root's files, less git's store and npm's installs, which no
// check reads.
func openTree(root string) (*tree, error) {
	// WalkDir does not enter a root that is itself a link
	root, err := filepath.EvalSymlinks(root)
	if err != nil {
		return nil, err
	}
	t := &tree{root: root, texts: map[string]string{}, parsed: map[string]*syntax.File{}}
	err = filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			// a directory this user cannot list holds nothing of the tree
			if d != nil && d.IsDir() && p != root {
				return fs.SkipDir
			}
			return err
		}
		if d.IsDir() && (d.Name() == ".git" || d.Name() == "node_modules") {
			return fs.SkipDir
		}
		if d.Type().IsRegular() {
			rel, err := filepath.Rel(root, p)
			if err != nil {
				return err
			}
			t.files = append(t.files, filepath.ToSlash(rel))
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	slices.Sort(t.files)
	if !t.has("hi.sh") {
		return nil, fmt.Errorf("%s is no say-hi tree: it has no hi.sh", root)
	}
	return t, nil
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
	b, err := os.ReadFile(filepath.Join(t.root, filepath.FromSlash(rel)))
	if err != nil {
		return "", err
	}
	t.texts[rel] = string(b)
	return t.texts[rel], nil
}

// lines is text split, with no last empty line for the final newline.
func (t *tree) lines(rel string) ([]string, error) {
	s, err := t.text(rel)
	if err != nil || s == "" {
		return nil, err
	}
	return strings.Split(strings.TrimSuffix(s, "\n"), "\n"), nil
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
	f, err := syntax.NewParser(syntax.Variant(syntax.LangBash)).Parse(strings.NewReader(s), rel)
	if err != nil {
		return nil, err
	}
	t.parsed[rel] = f
	return f, nil
}

// output is what a tool wrote into the checkout: mkpkg.sh's staged copy and
// the coverage drivers' reports, whose HTML embeds every traced source.
var output = []string{"dist", "coverage-report", "coverage-v2-report"}

// source lists the files under no output directory that keep passes.
func (t *tree) source(keep func(string) bool) []string {
	return t.list(func(rel string) bool {
		for _, dir := range strings.Split(path.Dir(rel), "/") {
			if slices.Contains(output, dir) {
				return false
			}
		}
		return keep(rel)
	})
}

// swept is tests/lib/lint.sh's _hi_lint_find: the files a lint holds to the
// gate, so neither agent config nor tests/scratch/'s one-off scripts.
func (t *tree) swept(exts ...string) []string {
	return t.list(func(rel string) bool {
		for _, dir := range append([]string{".claude", "tests/scratch"}, output...) {
			if strings.HasPrefix(rel, dir+"/") {
				return false
			}
		}
		return slices.Contains(exts, path.Ext(rel))
	})
}

// under lists the files below any of the paths, or that are one of them.
func (t *tree) under(paths ...string) []string {
	return t.list(func(rel string) bool {
		return slices.ContainsFunc(paths, func(p string) bool {
			return rel == p || strings.HasPrefix(rel, p+"/")
		})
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
	var out []string
	for _, h := range hits {
		out = append(out, h.String())
	}
	return out
}

// grep is the lines of files that re matches. Like grep over a whole tree, it
// passes over a binary file and one it cannot read.
func (t *tree) grep(re *regexp.Regexp, files []string) []hit {
	var hits []hit
	for _, rel := range files {
		s, err := t.text(rel)
		if err != nil || strings.IndexByte(s, 0) >= 0 {
			continue
		}
		for i, line := range strings.Split(s, "\n") {
			if re.MatchString(line) {
				hits = append(hits, hit{rel, i + 1, line})
			}
		}
	}
	return hits
}

// code is hits less the comments: half of what the sweeps look for is named
// in a note saying why it is not used.
func code(hits []hit) []hit {
	return slices.DeleteFunc(hits, hit.comment)
}
