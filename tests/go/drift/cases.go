package main

import (
	"fmt"
	"path"
	"regexp"
	"slices"
	"strings"

	"mvdan.cc/sh/v3/syntax"
)

// A case that fails has to say why on that first failure (docs/TESTING.md): a
// red label alone is no evidence, and a flake's rerun may pass. These checks
// read every function named test_* of a suite for an arm that says nothing.

// A slip is one such arm.
type slip struct {
	file string
	line int
	fn   string
	kind string
	text string
}

func (s slip) String() string {
	return fmt.Sprintf("%s:%d|%s|%s|%s", s.file, s.line, s.fn, s.kind, s.text)
}

// A script is a parsed suite and its text, which the slips quote.
type script struct {
	name string
	src  string
	file *syntax.File
}

func parseScript(name, src string) (script, error) {
	f, err := syntax.NewParser(syntax.Variant(syntax.LangBash)).Parse(strings.NewReader(src), name)
	return script{name, src, f}, err
}

func (s script) slip(fn, kind string, n syntax.Node) slip {
	text := strings.Join(strings.Fields(s.src[n.Pos().Offset():n.End().Offset()]), " ")
	if r := []rune(text); len(r) > 160 {
		text = string(r[:160])
	}
	return slip{s.name, int(n.Pos().Line()), fn, kind, text}
}

// functions is a script's own functions, those inside another left out.
func (s script) functions() []*syntax.FuncDecl {
	var out []*syntax.FuncDecl
	for _, st := range s.file.Stmts {
		if f, ok := st.Cmd.(*syntax.FuncDecl); ok {
			out = append(out, f)
		}
	}
	return out
}

func isCase(f *syntax.FuncDecl) bool { return strings.HasPrefix(f.Name.Value, "test_") }

// find reports whether visit holds for n or anything in it, a nested
// function's body aside.
func find(n syntax.Node, visit func(syntax.Node) bool) bool {
	hit := false
	syntax.Walk(n, func(n syntax.Node) bool {
		if _, nested := n.(*syntax.FuncDecl); hit || nested || n == nil {
			return false
		}
		hit = visit(n)
		return !hit
	})
	return hit
}

// here is find without what runs in a $( ) or <( ): it prints to its reader,
// and its return is its own.
func here(n syntax.Node, visit func(syntax.Node) bool) bool {
	hit := false
	syntax.Walk(n, func(n syntax.Node) bool {
		switch n.(type) {
		case nil, *syntax.FuncDecl, *syntax.CmdSubst, *syntax.ProcSubst:
			return false
		}
		hit = hit || visit(n)
		return !hit
	})
	return hit
}

func calls(n syntax.Node, match func(*syntax.CallExpr) bool) bool {
	return find(n, func(n syntax.Node) bool {
		c, ok := n.(*syntax.CallExpr)
		return ok && match(c)
	})
}

// multiline is a node laid out over several lines.
func multiline(n syntax.Node) bool { return n.Pos().Line() != n.End().Line() }

var reporter = regexp.MustCompile(`^_hi_(because|why|cecho|prints|refused|says|var_is|arrives|show_[a-z_]+|dump_[a-z_]+)$`)

// reports holds for a statement that prints: a reporter called in it, or a
// printf or echo that is neither captured, piped, nor sent to a file.
func reports(n syntax.Node) bool {
	if calls(n, func(c *syntax.CallExpr) bool { return reporter.MatchString(arg(c, 0)) }) {
		return true
	}
	piped := map[*syntax.Stmt]bool{}
	return here(n, func(n syntax.Node) bool {
		st, ok := n.(*syntax.Stmt)
		if !ok {
			return false
		}
		if b, ok := st.Cmd.(*syntax.BinaryCmd); ok && isPipe(b) {
			piped[b.X], piped[b.Y] = true, piped[st]
		}
		c := callOf(st)
		if arg(c, 0) != "echo" && arg(c, 0) != "printf" || arg(c, 1) == "-v" {
			return false
		}
		return !piped[st] && !slices.ContainsFunc(st.Redirs, toFile)
	})
}

func isPipe(b *syntax.BinaryCmd) bool { return b.Op == syntax.Pipe || b.Op == syntax.PipeAll }

func toFile(r *syntax.Redirect) bool {
	switch r.Op {
	case syntax.RdrOut, syntax.AppOut, syntax.RdrAll, syntax.AppAll, syntax.RdrClob:
		return r.N == nil || r.N.Value == "1"
	}
	return false
}

// returnsOne holds for a statement that fails its function itself.
func returnsOne(n syntax.Node) bool {
	return here(n, func(n syntax.Node) bool {
		c, ok := n.(*syntax.CallExpr)
		return ok && isReturnOne(c)
	})
}

func isReturnOne(c *syntax.CallExpr) bool { return arg(c, 0) == "return" && arg(c, 1) == "1" }

// orElse is every `x || y` in n.
func orElse(n syntax.Node, visit func(x, y *syntax.Stmt) bool) bool {
	return find(n, func(n syntax.Node) bool {
		b, ok := n.(*syntax.BinaryCmd)
		return ok && b.Op == syntax.OrStmt && visit(b.X, b.Y)
	})
}

func callOf(st *syntax.Stmt) *syntax.CallExpr {
	if c, ok := st.Cmd.(*syntax.CallExpr); ok {
		return c
	}
	return &syntax.CallExpr{}
}

// lastOf is the right end of a chain of ||, &&, and |.
func lastOf(st *syntax.Stmt) *syntax.Stmt {
	if b, ok := st.Cmd.(*syntax.BinaryCmd); ok {
		return lastOf(b.Y)
	}
	return st
}

// tests holds for a [ ] or [[ ]].
func tests(n syntax.Node) bool {
	switch n := n.(type) {
	case *syntax.TestClause:
		return true
	case *syntax.CallExpr:
		return arg(n, 0) == "["
	}
	return false
}

// hidden is each test in n that compares a command substitution and is then
// reported, from however far out: _hi_why prints the statement and its
// variables, so the value that was wrong is in neither. Captured into a
// variable on the line above, or handed to _hi_prints, the reason has it.
func hidden(n syntax.Node) []syntax.Node {
	var out []syntax.Node
	orElse(n, func(x, y *syntax.Stmt) bool {
		if name := arg(callOf(y), 0); name != "_hi_why" && name != "_hi_because" {
			return false
		}
		find(x, func(n syntax.Node) bool {
			if tests(n) && !slices.Contains(out, n) && find(n, isCmdSubst) {
				out = append(out, n)
			}
			return false
		})
		return false
	})
	return out
}

func isCmdSubst(n syntax.Node) bool {
	_, ok := n.(*syntax.CmdSubst)
	return ok
}

func hasFlag(c *syntax.CallExpr, flag string) bool {
	return slices.ContainsFunc(c.Args[1:], func(w *syntax.Word) bool {
		s, _ := literal(w)
		return strings.HasPrefix(s, "-") && !strings.HasPrefix(s, "--") && strings.Contains(s, flag)
	})
}

// asserts holds for a statement that is nothing but a check.
func asserts(st *syntax.Stmt) bool {
	if st.Negated || tests(st.Cmd) {
		return true
	}
	if b, ok := st.Cmd.(*syntax.BinaryCmd); ok && isPipe(b) {
		// the statement's own redirections are its last command's
		last := lastOf(b.Y)
		c := callOf(last)
		switch arg(c, 0) {
		case "python3":
			return arg(c, 1) == "-c"
		case "grep":
			return hasFlag(c, "q") || slices.ContainsFunc(last.Redirs, func(r *syntax.Redirect) bool {
				to, _ := literal(r.Word)
				return toFile(r) && to == "/dev/null"
			})
		}
		return false
	}
	c := callOf(st)
	switch arg(c, 0) {
	case "cmp", "diff":
		return true
	case "grep":
		return hasFlag(c, "q")
	}
	return false
}

// silentLast holds for a last statement whose status is the case's with
// nothing following to explain it.
func silentLast(st *syntax.Stmt) bool {
	switch cmd := st.Cmd.(type) {
	case *syntax.CallExpr:
		name := arg(cmd, 0)
		switch {
		case name == "return" && (len(cmd.Args) == 1 || arg(cmd, 1) == "0"), name == ":", name == "true",
			strings.HasPrefix(name, "test_"):
			return false
		}
	case *syntax.BinaryCmd:
		if end := arg(callOf(cmd.Y), 0); cmd.Op == syntax.OrStmt && (end == "true" || end == ":") {
			return false
		}
		// x || { ... } over several lines, whose arms are read one by one
		if splits(cmd.Y) {
			return false
		}
	case *syntax.FuncDecl:
		return false
	case *syntax.Block, *syntax.Subshell:
		// one with its output sent away has nothing left to say
		if splits(st) && len(st.Redirs) == 0 {
			return false
		}
	default:
		if splits(st) {
			return false
		}
	}
	return !returnsOne(st) && !reports(st)
}

func compound(st *syntax.Stmt) bool {
	switch st.Cmd.(type) {
	case *syntax.Block, *syntax.Subshell, *syntax.IfClause, *syntax.WhileClause, *syntax.ForClause, *syntax.CaseClause:
		return true
	}
	return false
}

// splits holds for a statement whose parts are steps of their own: a compound
// one over several lines, or an `x || y` either side of which is one.
func splits(st *syntax.Stmt) bool {
	if b, ok := st.Cmd.(*syntax.BinaryCmd); ok && !isPipe(b) {
		return splits(b.X) || splits(b.Y)
	}
	var inside []*syntax.Stmt
	switch cmd := st.Cmd.(type) {
	case *syntax.Block:
		inside = cmd.Stmts
	case *syntax.Subshell:
		inside = cmd.Stmts
	default:
		return compound(st) && multiline(st)
	}
	// `{ a &&` carried over lines is one condition, not a block of steps
	return inside[0].Pos().Line() != st.Pos().Line() || slices.ContainsFunc(inside, splits)
}

// A step is one statement of a case in source order; a compound one laid out
// over several lines is its head and then the steps inside it.
type step struct {
	node    syntax.Node
	reports bool
	fails   bool
}

func leaf(n syntax.Node) step { return step{n, reports(n), returnsOne(n)} }

func steps(stmts []*syntax.Stmt) []step {
	var out []step
	for _, st := range stmts {
		out = append(out, stepsOf(st)...)
	}
	return out
}

func stepsOf(st *syntax.Stmt) []step {
	if _, nested := st.Cmd.(*syntax.FuncDecl); nested {
		return nil
	}
	if !splits(st) {
		return []step{leaf(st)}
	}
	var out []step
	switch cmd := st.Cmd.(type) {
	case *syntax.BinaryCmd:
		return append(stepsOf(cmd.X), stepsOf(cmd.Y)...)
	case *syntax.Block:
		out = steps(cmd.Stmts)
	case *syntax.Subshell:
		out = steps(cmd.Stmts)
	case *syntax.WhileClause:
		out = append(steps(cmd.Cond), steps(cmd.Do)...)
	case *syntax.ForClause:
		out = steps(cmd.Do)
	case *syntax.CaseClause:
		for _, item := range cmd.Items {
			out = append(append(out, step{}), steps(item.Stmts)...)
		}
	case *syntax.IfClause:
		for c := cmd; c != nil; c = c.Else {
			out = append(append(out, steps(c.Cond)...), steps(c.Then)...)
		}
	}
	// its end is a step too, as an arm's pattern is: what was said before it is
	// that much further from what follows
	return append(out, step{})
}

// blocks calls visit on each statement list of a case, nested ones included.
func blocks(n syntax.Node, visit func([]*syntax.Stmt)) {
	here(n, func(n syntax.Node) bool {
		switch n := n.(type) {
		case *syntax.Block:
			visit(n.Stmts)
		case *syntax.Subshell:
			visit(n.Stmts)
		case *syntax.WhileClause:
			visit(n.Do)
		case *syntax.ForClause:
			visit(n.Do)
		case *syntax.IfClause:
			visit(n.Then)
		case *syntax.CaseItem:
			visit(n.Stmts)
		}
		return false
	})
}

// silentArms is every arm of a script's cases that says nothing, by kind:
//
//	return   a `return 1` with no reporter in its statement and none in the
//	         three before it (a block that prints, cleans up, then returns),
//	         or one with its reporter after the return
//	last     a last statement that is a bare assertion
//	subst    an assertion that compares a command substitution (hidden)
//	dropped  a check with statements after it in its block and nothing taking
//	         its status: a case runs under `if`, so `set -e` is off and the
//	         case carries on past the failure
//
// It passes over an arm inside a loop or an `if` that the case ends on, a
// helper the case calls, and a case written on one line, most of which are one
// helper's call.
func (s script) silentArms() []slip {
	var out []slip
	for _, f := range s.functions() {
		b, ok := f.Body.Cmd.(*syntax.Block)
		if !isCase(f) || !ok || len(b.Stmts) == 0 || !multiline(f) {
			continue
		}
		name, body := f.Name.Value, steps(b.Stmts)
		if last := b.Stmts[len(b.Stmts)-1]; silentLast(last) {
			out = append(out, s.slip(name, "last", last))
		}
		for i, st := range body {
			if st.node == nil {
				continue
			}
			said := slices.ContainsFunc(body[max(0, i-3):i+1], func(p step) bool { return p.reports })
			late := orElse(st.node, func(x, _ *syntax.Stmt) bool { return isReturnOne(callOf(lastOf(x))) })
			if st.fails && !said || late {
				out = append(out, s.slip(name, "return", st.node))
			}
		}
		for _, n := range hidden(f.Body) {
			out = append(out, s.slip(name, "subst", n))
		}
		blocks(f.Body, func(stmts []*syntax.Stmt) {
			for i := 0; i+1 < len(stmts); i++ {
				if asserts(stmts[i]) {
					out = append(out, s.slip(name, "dropped", stmts[i]))
				}
			}
		})
	}
	return out
}

// bareCases is every case that reads a wrapper's local and is not registered
// through it: run bare, what it reads is unset and it can still pass. A
// wrapper is a function that ends in "$@" with lowercase locals
// (`_hi_ctl_case test_...`).
func (s script) bareCases() []slip {
	locals := func(f *syntax.FuncDecl) []string {
		var names []string
		find(f.Body, func(n syntax.Node) bool {
			if d, ok := n.(*syntax.DeclClause); ok && d.Variant.Value == "local" {
				for _, a := range d.Args {
					if a.Name != nil {
						names = append(names, a.Name.Value)
					}
				}
			}
			return false
		})
		return names
	}
	owner := map[string]string{}
	wrappers := map[string]bool{}
	for _, f := range s.functions() {
		b, ok := f.Body.Cmd.(*syntax.Block)
		if !ok || len(b.Stmts) == 0 || !isAllArgs(b.Stmts[len(b.Stmts)-1]) {
			continue
		}
		for _, v := range locals(f) {
			if v[0] >= 'a' && v[0] <= 'z' {
				owner[v] = f.Name.Value
				wrappers[f.Name.Value] = true
			}
		}
	}
	through := map[string]string{}
	syntax.Walk(s.file, func(n syntax.Node) bool {
		if c, ok := n.(*syntax.CallExpr); ok {
			for i := range c.Args {
				if by, name := arg(c, i), arg(c, i+1); strings.HasPrefix(by, "_hi_") && strings.HasPrefix(name, "test_") {
					through[name] = by
				}
			}
		}
		return true
	})
	var out []slip
	for _, f := range s.functions() {
		name := f.Name.Value
		if !isCase(f) || wrappers[through[name]] {
			continue
		}
		reads, sets := map[string]bool{}, map[string]bool{}
		syntax.Walk(f.Body, func(n syntax.Node) bool {
			switch n := n.(type) {
			case *syntax.ParamExp:
				if n.Param != nil {
					reads[n.Param.Value] = true
				}
			case *syntax.Assign:
				if n.Name != nil {
					sets[n.Name.Value] = true
				}
			case *syntax.WordIter:
				sets[n.Name.Value] = true
			}
			return true
		})
		for _, v := range sortedKeys(owner) {
			if reads[v] && !sets[v] {
				out = append(out, slip{s.name, int(f.Pos().Line()), name, "wrapper",
					fmt.Sprintf("reads $%s, a local of %s, and is not registered through it", v, owner[v])})
			}
		}
	}
	return out
}

// isAllArgs holds for the statement "$@".
func isAllArgs(st *syntax.Stmt) bool {
	c := callOf(st)
	if len(c.Args) != 1 || len(c.Args[0].Parts) != 1 {
		return false
	}
	q, ok := c.Args[0].Parts[0].(*syntax.DblQuoted)
	return ok && len(q.Parts) == 1 && isParam(q.Parts[0], "@")
}

func isParam(p syntax.WordPart, names ...string) bool {
	e, ok := p.(*syntax.ParamExp)
	return ok && e.Param != nil && slices.Contains(names, e.Param.Value)
}

var transcript = regexp.MustCompile(`^_hi_(show_transcript|show_target|dump_log)`)

// loneFailures is every function that prints a failure in red with no
// transcript, target listing, or log beside it.
func (s script) loneFailures() []slip {
	var out []slip
	for _, f := range s.functions() {
		if calls(f.Body, func(c *syntax.CallExpr) bool { return transcript.MatchString(arg(c, 0)) }) {
			continue
		}
		find(f.Body, func(n syntax.Node) bool {
			c, ok := n.(*syntax.CallExpr)
			if !ok || arg(c, 0) != "_hi_cecho" || !slices.ContainsFunc(c.Args, isRed) {
				return false
			}
			out = append(out, s.slip(f.Name.Value, "transcript", c))
			return true
		})
	}
	return out
}

func isRed(w *syntax.Word) bool {
	if len(w.Parts) != 1 {
		return false
	}
	q, ok := w.Parts[0].(*syntax.DblQuoted)
	return ok && len(q.Parts) == 1 && isParam(q.Parts[0], "RED", "BRRED")
}

func (t *tree) suites() ([]script, error) {
	var out []script
	for _, rel := range t.under("tests") {
		if !strings.HasSuffix(rel, "_test.sh") {
			continue
		}
		src, err := t.text(rel)
		if err != nil {
			return nil, err
		}
		s, err := parseScript(rel, src)
		if err != nil {
			return nil, err
		}
		out = append(out, s)
	}
	return out, nil
}

func checkCaseReasons(t *tree, r *report) error {
	suites, err := t.suites()
	if err != nil {
		return err
	}
	for _, c := range []struct {
		scan            func(script) []slip
		in              string
		ok, what, label string
	}{
		{
			script.silentArms, "",
			fmt.Sprintf("every failing arm of %d suites' cases says why", len(suites)),
			"says nothing, or not the value, when it fails",
			`end it in _hi_because "<why>" or _hi_why <variable>..., a substitution captured first`,
		},
		{
			script.bareCases, "",
			"every case that reads a wrapper's state is registered through it",
			"reads a wrapper's state without the wrapper",
			"register it through the wrapper",
		},
		{
			script.loneFailures, "tests/targets",
			"every end-to-end failure line has its session beside it",
			"a failure line with no transcript beside it",
			"add _hi_show_transcript or _hi_show_target",
		},
	} {
		var bad []finding
		for _, s := range suites {
			if c.in != "" && path.Dir(s.name) != c.in {
				continue
			}
			for _, sl := range c.scan(s) {
				bad = append(bad, finding{
					verdict: found,
					left:    fmt.Sprintf("%s:%d: %s - %s|%s|%s", sl.file, sl.line, c.what, sl.fn, sl.kind, sl.text),
					label:   fmt.Sprintf("case reasons: %s:%d %s (%s) - %s", sl.file, sl.line, sl.fn, sl.kind, c.label),
				})
			}
		}
		r.check(c.ok, bad...)
	}
	return nil
}

var (
	helperName = regexp.MustCompile(`^_hi_[a-z0-9_]+$`)
	helperDef  = regexp.MustCompile(`function (_hi_[a-z0-9_]+)|(?:^|[^A-Za-z0-9_])(_hi_[a-z0-9_]+)\(\)`)
	prefixed   = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*=`)
)

// subjects is every _hi_* a script negates or hands a reporter to run.
func (s script) subjects() []string {
	var out []string
	add := func(name string) {
		if helperName.MatchString(name) {
			out = append(out, name)
		}
	}
	syntax.Walk(s.file, func(n syntax.Node) bool {
		switch n := n.(type) {
		case *syntax.Stmt:
			if n.Negated {
				add(arg(callOf(n), 0))
			}
		case *syntax.CallExpr:
			switch arg(n, 0) {
			case "_hi_prints", "_hi_var_is", "_hi_says", "_hi_refused":
				for i := 2; i < len(n.Args); i++ {
					if word, _ := literal(n.Args[i]); !prefixed.MatchString(word) {
						add(arg(n, i))
						break
					}
				}
			}
		}
		return true
	})
	return out
}

// checkCaseSubjects: a negated helper passes on a name nothing defines (`! f`
// is true at exit 127), so every one a case negates or reports through has to
// be defined somewhere. The definitions are matched as text: a stub's is in a
// fixture's quotes, and some files are another shell's.
func checkCaseSubjects(t *tree, r *report) error {
	suites, err := t.suites()
	if err != nil {
		return err
	}
	defined := map[string]bool{}
	for _, h := range t.grep(helperDef, t.under("hi.sh", "load.sh", "common", "scripts", "tests", "packaging")) {
		for _, m := range helperDef.FindAllStringSubmatch(h.text, -1) {
			defined[m[1]+m[2]] = true
		}
	}
	missing := map[string]bool{}
	for _, s := range suites {
		for _, name := range s.subjects() {
			if !defined[name] {
				missing[name] = true
			}
		}
	}
	var bad []finding
	for _, name := range sortedKeys(missing) {
		bad = append(bad, finding{
			verdict: found, left: "a case runs " + name + ", which nothing defines",
			label: "case subjects: " + name + " is defined nowhere, so the case passes",
		})
	}
	r.check("every helper a case negates or reports through is defined", bad...)
	return nil
}
