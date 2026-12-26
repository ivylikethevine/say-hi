package main

import (
	"fmt"
	"io"
	"strings"
)

// A verdict is the word at the right edge of a red row.
type verdict string

const (
	failed  verdict = "FAILED"
	found   verdict = "FOUND"
	ignored verdict = "IGNORED"
)

// A finding is one red row: left as the row reads, label as the runner's
// recap names it, and text, if any, indented under the row.
type finding struct {
	verdict verdict
	left    string
	label   string
	text    []string
}

// report writes the records tests/lib/lint.sh's _hi_lint_drift reads, one a
// line, tab-separated, no field empty:
//
//	head  <heading>
//	ok    <row>
//	skip  <row>  <reason>
//	fail  <verdict>  <label>  <row>
//	text  <line under the fail above>
//	end   <checks run>  <rows failed>
//
// A stream with no end record is a run that died.
type report struct {
	out    io.Writer
	total  int
	failed int
}

func (r *report) record(kind string, fields ...string) {
	for i, f := range fields {
		// read splits on tabs, and reads two together as one
		f = strings.NewReplacer("\t", " ", "\n", " ").Replace(f)
		if f == "" {
			f = "-"
		}
		fields[i] = f
	}
	fmt.Fprintln(r.out, kind+"\t"+strings.Join(fields, "\t"))
}

func (r *report) head(text string)     { r.record("head", text) }
func (r *report) ok(row string)        { r.record("ok", row) }
func (r *report) skip(row, why string) { r.record("skip", row, why) }
func (r *report) end()                 { r.record("end", fmt.Sprint(r.total), fmt.Sprint(r.failed)) }

// check counts one check: a red row for each finding, or, with none, the
// green row ok ("" for a check whose green row another one prints).
func (r *report) check(ok string, findings ...finding) {
	r.total++
	if len(findings) == 0 && ok != "" {
		r.ok(ok)
	}
	for _, f := range findings {
		r.failed++
		if f.verdict == "" {
			f.verdict = failed
		}
		r.record("fail", string(f.verdict), f.label, f.left)
		for _, line := range f.text {
			r.record("text", line)
		}
	}
}
