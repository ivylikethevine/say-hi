package main

import (
	"fmt"
	"strings"

	"mvdan.cc/sh/v3/syntax"
)

// literal is a word's text up to the first expansion in it, its quotes gone,
// and whether that was all of it.
func literal(w *syntax.Word) (string, bool) {
	if w == nil {
		return "", true
	}
	return literalParts(w.Parts)
}

func literalParts(parts []syntax.WordPart) (string, bool) {
	var b strings.Builder
	for _, p := range parts {
		switch p := p.(type) {
		case *syntax.Lit:
			b.WriteString(p.Value)
		case *syntax.SglQuoted:
			b.WriteString(p.Value)
		case *syntax.DblQuoted:
			s, whole := literalParts(p.Parts)
			b.WriteString(s)
			if !whole {
				return b.String(), false
			}
		default:
			return b.String(), false
		}
	}
	return b.String(), true
}

// arg is a call's nth word where it is one literal, else "".
func arg(c *syntax.CallExpr, n int) string {
	if n >= len(c.Args) {
		return ""
	}
	if s, whole := literal(c.Args[n]); whole {
		return s
	}
	return ""
}

// An assignment is a variable given a value the file spells out.
type assignment struct {
	name  string
	value string
}

// assignments lists every scalar a file sets to a literal, in its order.
func (t *tree) assignments(rel string) ([]assignment, error) {
	f, err := t.bash(rel)
	if err != nil {
		return nil, err
	}
	var out []assignment
	syntax.Walk(f, func(n syntax.Node) bool {
		if a, ok := n.(*syntax.Assign); ok && a.Name != nil && !a.Naked && !a.Append && a.Array == nil && a.Index == nil {
			if v, whole := literal(a.Value); whole {
				out = append(out, assignment{a.Name.Value, v})
			}
		}
		return true
	})
	return out, nil
}

// scalar is the first literal value a file gives name, or "".
func (t *tree) scalar(rel, name string) (string, error) {
	all, err := t.assignments(rel)
	if err != nil {
		return "", err
	}
	for _, a := range all {
		if a.name == name && a.value != "" {
			return a.value, nil
		}
	}
	return "", nil
}

// array is the elements of the first `name=( ... )` in a file, each up to its
// first expansion.
func (t *tree) array(rel, name string) ([]string, error) {
	f, err := t.bash(rel)
	if err != nil {
		return nil, err
	}
	var out []string
	syntax.Walk(f, func(n syntax.Node) bool {
		if a, ok := n.(*syntax.Assign); ok && out == nil && a.Name != nil && a.Name.Value == name && a.Array != nil {
			for _, e := range a.Array.Elems {
				s, _ := literal(e.Value)
				out = append(out, s)
			}
		}
		return true
	})
	if out == nil {
		return nil, fmt.Errorf("%s has no %s=( ... )", rel, name)
	}
	return out, nil
}
