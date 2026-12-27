package main

import (
	"strings"

	"mvdan.cc/sh/v3/syntax"
)

const (
	// nameWord, argWord and secondArg are a call's word indexes: its command,
	// and the first two words handed to it.
	nameWord  = 0
	argWord   = 1
	secondArg = 2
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
	var text strings.Builder

	for _, part := range parts {
		piece, whole := literalPart(part)

		_, _ = text.WriteString(piece)

		if !whole {
			return text.String(), false
		}
	}

	return text.String(), true
}

// literalPart is literal for one part of a word.
func literalPart(part syntax.WordPart) (string, bool) {
	switch part := part.(type) {
	case *syntax.Lit:
		return part.Value, true
	case *syntax.SglQuoted:
		return part.Value, true
	case *syntax.DblQuoted:
		return literalParts(part.Parts)
	default:
		return "", false
	}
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

// scalarOf is node where it sets a scalar to a literal.
func scalarOf(node syntax.Node) (assignment, bool) {
	assign, ok := node.(*syntax.Assign)
	if !ok || assign.Name == nil || assign.Naked || assign.Append || assign.Array != nil ||
		assign.Index != nil {
		return assignment{name: "", value: ""}, false
	}

	value, whole := literal(assign.Value)

	return assignment{assign.Name.Value, value}, whole
}

// assignments lists every scalar a file sets to a literal, in its order.
func (t *tree) assignments(rel string) ([]assignment, error) {
	file, err := t.bash(rel)
	if err != nil {
		return nil, err
	}

	var out []assignment

	syntax.Walk(file, func(node syntax.Node) bool {
		if set, ok := scalarOf(node); ok {
			out = append(out, set)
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

// elements is the values of node where it is `name=( ... )`, each up to its
// first expansion, or nil.
func elements(node syntax.Node, name string) []string {
	assign, ok := node.(*syntax.Assign)
	if !ok || assign.Name == nil || assign.Name.Value != name || assign.Array == nil {
		return nil
	}

	out := make([]string, none, len(assign.Array.Elems))
	for _, elem := range assign.Array.Elems {
		text, _ := literal(elem.Value)
		out = append(out, text)
	}

	return out
}

// array is the elements of the first `name=( ... )` in a file that has any.
func (t *tree) array(rel, name string) ([]string, error) {
	file, err := t.bash(rel)
	if err != nil {
		return nil, err
	}

	var out []string

	syntax.Walk(file, func(node syntax.Node) bool {
		if len(out) == none {
			out = elements(node, name)
		}

		return true
	})

	if len(out) == none {
		return nil, missingError{rel, name + "=( ... )"}
	}

	return out, nil
}
