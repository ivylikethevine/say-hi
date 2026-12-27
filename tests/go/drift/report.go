package main

import (
	"fmt"
	"io"
	"strconv"
	"strings"
)

// A verdict is the word at the right edge of a red row.
type verdict string

const (
	failed  verdict = "FAILED"
	found   verdict = "FOUND"
	ignored verdict = "IGNORED"
)

const (
	// tab parts a record's fields.
	tab = "\t"
	// blank stands in for a field with nothing in it.
	blank = "-"
)

// A finding is one red row: left as the row reads, label as the runner's
// recap names it, and text, if any, indented under the row.
type finding struct {
	verdict verdict
	left    string
	label   string
	text    []string
}

// failure is a red row of the plain verdict, with nothing under it.
func failure(left, label string) finding {
	return finding{verdict: failed, left: left, label: label, text: nil}
}

// sighting is a red row of something found, with nothing under it.
func sighting(left, label string) finding {
	return finding{verdict: found, left: left, label: label, text: nil}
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
// A stream with no end record is a run that died. The first write that fails
// is kept, and nothing is written after it.
type report struct {
	out    io.Writer
	err    error
	total  int
	failed int
}

func newReport(out io.Writer) *report {
	return &report{out: out, err: nil, total: none, failed: none}
}

func (r *report) record(kind string, fields ...string) {
	// read splits on tabs, and reads two together as one
	flat := strings.NewReplacer(tab, " ", "\n", " ")
	for idx, field := range fields {
		field = flat.Replace(field)
		if field == "" {
			field = blank
		}

		fields[idx] = field
	}

	if r.err == nil {
		_, r.err = fmt.Fprintln(r.out, kind+tab+strings.Join(fields, tab))
	}
}

func (r *report) head(text string)     { r.record("head", text) }
func (r *report) ok(row string)        { r.record("ok", row) }
func (r *report) skip(row, why string) { r.record("skip", row, why) }

func (r *report) end() {
	r.record("end", strconv.Itoa(r.total), strconv.Itoa(r.failed))
}

// check counts one check: a red row for each finding, or, with none, the
// green row ok ("" for a check whose green row another one prints).
func (r *report) check(ok string, findings ...finding) {
	r.total++
	if len(findings) == none && ok != "" {
		r.ok(ok)
	}

	for _, red := range findings {
		r.failed++
		if red.verdict == "" {
			red.verdict = failed
		}

		r.record("fail", string(red.verdict), red.label, red.left)

		for _, line := range red.text {
			r.record("text", line)
		}
	}
}
