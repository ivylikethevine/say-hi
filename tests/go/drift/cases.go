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

const (
	// casePrefix starts a case's name, helperPrefix a helper's.
	casePrefix   = "test_"
	helperPrefix = "_hi_"
	// returnWord is the command, and kindReturn the kind of slip it makes.
	returnWord = "return"
	// The kinds of slip, as silentArms, bareCases and loneFailures name them.
	kindReturn     = "return"
	kindLast       = "last"
	kindSubst      = "subst"
	kindDropped    = "dropped"
	kindWrapper    = "wrapper"
	kindTranscript = "transcript"
	// quoteCap is how much of a statement a slip quotes, in characters.
	quoteCap = 160
	// lookBack is how many steps before a return may say why for it.
	lookBack = 3
)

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
	file, err := parseBash(name, src)

	return script{name, src, file}, err
}

func (s script) slip(caseName, kind string, node syntax.Node) slip {
	text := strings.Join(strings.Fields(s.src[node.Pos().Offset():node.End().Offset()]), " ")
	if runes := []rune(text); len(runes) > quoteCap {
		text = string(runes[:quoteCap])
	}

	return slip{s.name, int(node.Pos().Line()), caseName, kind, text}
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

func isCase(f *syntax.FuncDecl) bool { return strings.HasPrefix(f.Name.Value, casePrefix) }

// find reports whether visit holds for node or anything in it, a nested
// function's body aside.
func find(node syntax.Node, visit func(syntax.Node) bool) bool {
	seen := false

	syntax.Walk(node, func(inner syntax.Node) bool {
		if _, nested := inner.(*syntax.FuncDecl); seen || nested || inner == nil {
			return false
		}

		seen = visit(inner)

		return !seen
	})

	return seen
}

// here is find without what runs in a $( ) or <( ): it prints to its reader,
// and its return is its own.
func here(node syntax.Node, visit func(syntax.Node) bool) bool {
	seen := false

	syntax.Walk(node, func(inner syntax.Node) bool {
		switch inner.(type) {
		case nil, *syntax.FuncDecl, *syntax.CmdSubst, *syntax.ProcSubst:
			return false
		default:
			seen = seen || visit(inner)

			return !seen
		}
	})

	return seen
}

func calls(node syntax.Node, match func(*syntax.CallExpr) bool) bool {
	return find(node, func(inner syntax.Node) bool {
		c, ok := inner.(*syntax.CallExpr)

		return ok && match(c)
	})
}

// multiline is a node laid out over several lines.
func multiline(node syntax.Node) bool { return node.Pos().Line() != node.End().Line() }

var reporter = regexp.MustCompile(`^_hi_(because|why|cecho|prints|refused|says|var_is|arrives|` +
	`show_[a-z_]+|dump_[a-z_]+)$`)

func isReporter(c *syntax.CallExpr) bool { return reporter.MatchString(arg(c, nameWord)) }

// reports holds for a statement that prints: a reporter called in it, or a
// printf or echo that is neither captured, piped, nor sent to a file.
func reports(node syntax.Node) bool {
	if calls(node, isReporter) {
		return true
	}

	piped := map[*syntax.Stmt]bool{}

	return here(node, func(inner syntax.Node) bool {
		stmt, ok := inner.(*syntax.Stmt)

		return ok && prints(stmt, piped)
	})
}

// prints holds for an echo or printf that is neither captured, piped, nor
// sent to a file. A pipe it meets marks its two sides in piped, which the
// walk reaches after it.
func prints(stmt *syntax.Stmt, piped map[*syntax.Stmt]bool) bool {
	if bin, ok := stmt.Cmd.(*syntax.BinaryCmd); ok && isPipe(bin) {
		piped[bin.X], piped[bin.Y] = true, piped[stmt]
	}

	call := callOf(stmt)
	if name := arg(call, nameWord); name != "echo" && name != "printf" ||
		arg(call, argWord) == "-v" {
		return false
	}

	return !piped[stmt] && !slices.ContainsFunc(stmt.Redirs, toFile)
}

func isPipe(b *syntax.BinaryCmd) bool { return b.Op == syntax.Pipe || b.Op == syntax.PipeAll }

func toFile(redir *syntax.Redirect) bool {
	switch redir.Op {
	case syntax.RdrOut, syntax.AppOut, syntax.RdrAll, syntax.AppAll, syntax.RdrClob:
		return redir.N == nil || redir.N.Value == "1"
	default:
		return false
	}
}

// toNull is a redirection of the output to /dev/null.
func toNull(redir *syntax.Redirect) bool {
	to, _ := literal(redir.Word)

	return toFile(redir) && to == "/dev/null"
}

// returnsOne holds for a statement that fails its function itself.
func returnsOne(node syntax.Node) bool {
	return here(node, func(inner syntax.Node) bool {
		c, ok := inner.(*syntax.CallExpr)

		return ok && isReturnOne(c)
	})
}

func isReturnOne(c *syntax.CallExpr) bool {
	return arg(c, nameWord) == returnWord && arg(c, argWord) == "1"
}

// orElse is every `x || y` in node.
func orElse(node syntax.Node, visit func(x, y *syntax.Stmt) bool) bool {
	return find(node, func(inner syntax.Node) bool {
		b, ok := inner.(*syntax.BinaryCmd)

		return ok && b.Op == syntax.OrStmt && visit(b.X, b.Y)
	})
}

func callOf(st *syntax.Stmt) *syntax.CallExpr {
	if c, ok := st.Cmd.(*syntax.CallExpr); ok {
		return c
	}

	return &syntax.CallExpr{Assigns: nil, Args: nil}
}

// lastOf is the right end of a chain of ||, &&, and |.
func lastOf(st *syntax.Stmt) *syntax.Stmt {
	if b, ok := st.Cmd.(*syntax.BinaryCmd); ok {
		return lastOf(b.Y)
	}

	return st
}

// tests holds for a [ ] or [[ ]].
func tests(node syntax.Node) bool {
	switch node := node.(type) {
	case *syntax.TestClause:
		return true
	case *syntax.CallExpr:
		return arg(node, nameWord) == "["
	default:
		return false
	}
}

// hidden is each test in node that compares a command substitution and is
// then reported, from however far out: _hi_why prints the statement and its
// variables, so the value that was wrong is in neither. Captured into a
// variable on the line above, or handed to _hi_prints, the reason has it.
func hidden(node syntax.Node) []syntax.Node {
	var out []syntax.Node

	orElse(node, func(x, y *syntax.Stmt) bool {
		if name := arg(callOf(y), nameWord); name == "_hi_why" || name == "_hi_because" {
			out = comparisons(out, x)
		}

		return false
	})

	return out
}

// comparisons adds to out each test in stmt that compares a command
// substitution and is not in out yet.
func comparisons(out []syntax.Node, stmt *syntax.Stmt) []syntax.Node {
	find(stmt, func(node syntax.Node) bool {
		if tests(node) && !slices.Contains(out, node) && find(node, isCmdSubst) {
			out = append(out, node)
		}

		return false
	})

	return out
}

func isCmdSubst(node syntax.Node) bool {
	_, ok := node.(*syntax.CmdSubst)

	return ok
}

func hasFlag(c *syntax.CallExpr, flag string) bool {
	return slices.ContainsFunc(c.Args[argWord:], func(w *syntax.Word) bool {
		s, _ := literal(w)

		return strings.HasPrefix(s, "-") && !strings.HasPrefix(s, "--") && strings.Contains(s, flag)
	})
}

// asserts holds for a statement that is nothing but a check.
func asserts(stmt *syntax.Stmt) bool {
	if stmt.Negated || tests(stmt.Cmd) {
		return true
	}

	if bin, ok := stmt.Cmd.(*syntax.BinaryCmd); ok && isPipe(bin) {
		// the statement's own redirections are its last command's
		return assertsLast(lastOf(bin.Y))
	}

	call := callOf(stmt)

	switch arg(call, nameWord) {
	case "cmp", "diff":
		return true
	case "grep":
		return hasFlag(call, "q")
	default:
		return false
	}
}

// assertsLast holds for a pipe's last command where it is a check.
func assertsLast(last *syntax.Stmt) bool {
	call := callOf(last)

	switch arg(call, nameWord) {
	case "python3":
		return arg(call, argWord) == "-c"
	case "grep":
		return hasFlag(call, "q") || slices.ContainsFunc(last.Redirs, toNull)
	default:
		return false
	}
}

// silentLast holds for a last statement whose status is the case's with
// nothing following to explain it.
func silentLast(stmt *syntax.Stmt) bool {
	return !excused(stmt) && !returnsOne(stmt) && !reports(stmt)
}

// excused holds for a last statement whose status needs no reason: one that
// cannot fail, a function, or one whose parts are steps read one by one.
func excused(stmt *syntax.Stmt) bool {
	switch cmd := stmt.Cmd.(type) {
	case *syntax.CallExpr:
		return passes(cmd)
	case *syntax.BinaryCmd:
		// x || { ... } over several lines, whose arms are read one by one
		return cmd.Op == syntax.OrStmt && isNoop(arg(callOf(cmd.Y), nameWord)) || splits(cmd.Y)
	case *syntax.FuncDecl:
		return true
	case *syntax.Block, *syntax.Subshell:
		// one with its output sent away has nothing left to say
		return splits(stmt) && len(stmt.Redirs) == none
	default:
		return splits(stmt)
	}
}

// passes is a call that cannot fail: a bare return or `return 0`, a no-op,
// or another case.
func passes(call *syntax.CallExpr) bool {
	name := arg(call, nameWord)
	if name == returnWord {
		return len(call.Args) == one || arg(call, argWord) == "0"
	}

	return isNoop(name) || strings.HasPrefix(name, casePrefix)
}

func isNoop(name string) bool { return name == "true" || name == ":" }

func compound(stmt *syntax.Stmt) bool {
	switch stmt.Cmd.(type) {
	case *syntax.Block, *syntax.Subshell, *syntax.IfClause,
		*syntax.WhileClause, *syntax.ForClause, *syntax.CaseClause:
		return true
	default:
		return false
	}
}

// blockOf is the statements of a { } or a ( ), or nil.
func blockOf(stmt *syntax.Stmt) []*syntax.Stmt {
	switch cmd := stmt.Cmd.(type) {
	case *syntax.Block:
		return cmd.Stmts
	case *syntax.Subshell:
		return cmd.Stmts
	default:
		return nil
	}
}

// splits holds for a statement whose parts are steps of their own: a compound
// one over several lines, or an `x || y` either side of which is one.
func splits(stmt *syntax.Stmt) bool {
	if bin, ok := stmt.Cmd.(*syntax.BinaryCmd); ok && !isPipe(bin) {
		return splits(bin.X) || splits(bin.Y)
	}

	inside := blockOf(stmt)
	if inside == nil {
		return compound(stmt) && multiline(stmt)
	}

	// `{ a &&` carried over lines is one condition, not a block of steps
	return inside[first].Pos().Line() != stmt.Pos().Line() || slices.ContainsFunc(inside, splits)
}

// A step is one statement of a case in source order; a compound one laid out
// over several lines is its head and then the steps inside it.
type step struct {
	node    syntax.Node
	reports bool
	fails   bool
}

func leaf(node syntax.Node) step { return step{node, reports(node), returnsOne(node)} }

// boundary is the step an arm's pattern, or a compound's end, stands for.
func boundary() step { return step{node: nil, reports: false, fails: false} }

func steps(stmts []*syntax.Stmt) []step {
	out := make([]step, none, len(stmts))
	for _, st := range stmts {
		out = append(out, stepsOf(st)...)
	}

	return out
}

func stepsOf(stmt *syntax.Stmt) []step {
	if _, nested := stmt.Cmd.(*syntax.FuncDecl); nested {
		return nil
	}

	if !splits(stmt) {
		return []step{leaf(stmt)}
	}

	if bin, ok := stmt.Cmd.(*syntax.BinaryCmd); ok {
		return append(stepsOf(bin.X), stepsOf(bin.Y)...)
	}

	// its end is a step too, as an arm's pattern is: what was said before it is
	// that much further from what follows
	return append(innerSteps(stmt.Cmd), boundary())
}

// innerSteps is the steps inside a compound command.
func innerSteps(cmd syntax.Command) []step {
	switch cmd := cmd.(type) {
	case *syntax.Block:
		return steps(cmd.Stmts)
	case *syntax.Subshell:
		return steps(cmd.Stmts)
	case *syntax.WhileClause:
		return append(steps(cmd.Cond), steps(cmd.Do)...)
	case *syntax.ForClause:
		return steps(cmd.Do)
	case *syntax.CaseClause:
		return armSteps(cmd)
	case *syntax.IfClause:
		return branchSteps(cmd)
	default:
		return nil
	}
}

// armSteps is a case clause's steps, each arm's after a boundary.
func armSteps(clause *syntax.CaseClause) []step {
	out := make([]step, none, len(clause.Items))
	for _, item := range clause.Items {
		out = append(append(out, boundary()), steps(item.Stmts)...)
	}

	return out
}

// branchSteps is an if's steps: each branch's condition, then its body.
func branchSteps(clause *syntax.IfClause) []step {
	var out []step
	for branch := clause; branch != nil; branch = branch.Else {
		out = append(append(out, steps(branch.Cond)...), steps(branch.Then)...)
	}

	return out
}

// listOf is the statement list a node holds as a block of steps, or nil.
func listOf(node syntax.Node) []*syntax.Stmt {
	switch node := node.(type) {
	case *syntax.Block:
		return node.Stmts
	case *syntax.Subshell:
		return node.Stmts
	case *syntax.WhileClause:
		return node.Do
	case *syntax.ForClause:
		return node.Do
	case *syntax.IfClause:
		return node.Then
	case *syntax.CaseItem:
		return node.Stmts
	default:
		return nil
	}
}

// blocks calls visit on each statement list of a case, nested ones included.
func blocks(node syntax.Node, visit func([]*syntax.Stmt)) {
	here(node, func(inner syntax.Node) bool {
		visit(listOf(inner))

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

	for _, fn := range s.functions() {
		body, ok := fn.Body.Cmd.(*syntax.Block)
		if isCase(fn) && ok && len(body.Stmts) > none && multiline(fn) {
			out = append(out, s.caseArms(fn.Name.Value, fn.Body, body.Stmts)...)
		}
	}

	return out
}

// caseArms is silentArms over one case, its body and that body's statements.
func (s script) caseArms(name string, body *syntax.Stmt, stmts []*syntax.Stmt) []slip {
	var out []slip
	if last := stmts[len(stmts)-one]; silentLast(last) {
		out = append(out, s.slip(name, kindLast, last))
	}

	out = append(out, s.returns(name, steps(stmts))...)
	for _, node := range hidden(body) {
		out = append(out, s.slip(name, kindSubst, node))
	}

	return append(out, s.dropped(name, body)...)
}

// returns is a slip for each of a case's steps that returns silently.
func (s script) returns(name string, body []step) []slip {
	var out []slip

	for at := range body {
		if silentReturn(body, at) {
			out = append(out, s.slip(name, kindReturn, body[at].node))
		}
	}

	return out
}

// silentReturn holds for a step that fails its case with no reporter in it
// or the steps before it, or with its reporter after the return.
func silentReturn(body []step, pos int) bool {
	if body[pos].node == nil {
		return false
	}

	window := body[max(none, pos-lookBack) : pos+one]
	said := slices.ContainsFunc(window, func(prior step) bool { return prior.reports })
	late := orElse(body[pos].node, func(x, _ *syntax.Stmt) bool {
		return isReturnOne(callOf(lastOf(x)))
	})

	return body[pos].fails && !said || late
}

// dropped is a slip for each check with statements after it in its block.
func (s script) dropped(name string, body *syntax.Stmt) []slip {
	var out []slip

	blocks(body, func(stmts []*syntax.Stmt) {
		for idx, stmt := range stmts {
			if idx+one < len(stmts) && asserts(stmt) {
				out = append(out, s.slip(name, kindDropped, stmt))
			}
		}
	})

	return out
}

// bareCases is every case that reads a wrapper's local and is not registered
// through it: run bare, what it reads is unset and it can still pass. A
// wrapper is a function that ends in "$@" with lowercase locals
// (`_hi_ctl_case test_...`).
func (s script) bareCases() []slip {
	wrapped := s.wrapperLocals()
	through := s.registrations()

	var out []slip

	for _, fn := range s.functions() {
		if isCase(fn) && !wrapped.wrappers[through[fn.Name.Value]] {
			out = append(out, s.unwrapped(fn, wrapped.owner)...)
		}
	}

	return out
}

// A wrapping maps each lowercase local of a wrapper to the wrapper, and names
// every wrapper.
type wrapping struct {
	owner    map[string]string
	wrappers map[string]bool
}

func (s script) wrapperLocals() wrapping {
	wrapped := wrapping{owner: map[string]string{}, wrappers: map[string]bool{}}

	for _, decl := range s.functions() {
		if endsInAllArgs(decl) {
			wrapped.add(decl)
		}
	}

	return wrapped
}

// add takes in a wrapper's lowercase locals, and the wrapper where it has one.
func (w wrapping) add(decl *syntax.FuncDecl) {
	for _, name := range locals(decl) {
		if isLower(name[first]) {
			w.owner[name] = decl.Name.Value
			w.wrappers[decl.Name.Value] = true
		}
	}
}

func isLower(char byte) bool { return char >= 'a' && char <= 'z' }

// endsInAllArgs is a function whose last statement is "$@".
func endsInAllArgs(fn *syntax.FuncDecl) bool {
	body, ok := fn.Body.Cmd.(*syntax.Block)

	return ok && len(body.Stmts) > none && isAllArgs(body.Stmts[len(body.Stmts)-one])
}

// locals is every name a function declares local.
func locals(fn *syntax.FuncDecl) []string {
	var out []string

	find(fn.Body, func(node syntax.Node) bool {
		if decl, ok := node.(*syntax.DeclClause); ok && decl.Variant.Value == "local" {
			out = append(out, declared(decl)...)
		}

		return false
	})

	return out
}

func declared(decl *syntax.DeclClause) []string {
	var out []string

	for _, assign := range decl.Args {
		if assign.Name != nil {
			out = append(out, assign.Name.Value)
		}
	}

	return out
}

// registrations maps each case a _hi_* call is handed to, as the word after
// it, to that call's word.
func (s script) registrations() map[string]string {
	through := map[string]string{}

	syntax.Walk(s.file, func(node syntax.Node) bool {
		if call, ok := node.(*syntax.CallExpr); ok {
			register(call, through)
		}

		return true
	})

	return through
}

func register(call *syntax.CallExpr, through map[string]string) {
	for idx := range call.Args {
		by, name := arg(call, idx), arg(call, idx+one)
		if strings.HasPrefix(by, helperPrefix) && strings.HasPrefix(name, casePrefix) {
			through[name] = by
		}
	}
}

// unwrapped is a slip for each wrapper's local that a case reads and does not
// set.
func (s script) unwrapped(decl *syntax.FuncDecl, owner map[string]string) []slip {
	use := uses(decl.Body)

	var out []slip

	for _, name := range sortedKeys(owner) {
		if use.reads[name] && !use.sets[name] {
			text := fmt.Sprintf("reads $%s, a local of %s, and is not registered through it",
				name, owner[name])
			line := int(decl.Pos().Line())
			out = append(out, slip{s.name, line, decl.Name.Value, kindWrapper, text})
		}
	}

	return out
}

// A usage is the names a function body reads and the ones it sets.
type usage struct {
	reads, sets map[string]bool
}

func uses(body *syntax.Stmt) usage {
	use := usage{reads: map[string]bool{}, sets: map[string]bool{}}
	syntax.Walk(body, use.visit)

	return use
}

func (u usage) visit(node syntax.Node) bool {
	switch node := node.(type) {
	case *syntax.ParamExp:
		mark(u.reads, node.Param)
	case *syntax.Assign:
		mark(u.sets, node.Name)
	case *syntax.WordIter:
		mark(u.sets, node.Name)
	default:
	}

	return true
}

func mark(names map[string]bool, name *syntax.Lit) {
	if name != nil {
		names[name.Value] = true
	}
}

// isAllArgs holds for the statement "$@".
func isAllArgs(st *syntax.Stmt) bool {
	c := callOf(st)

	return len(c.Args) == one && isQuotedParam(c.Args[first], "@")
}

// isQuotedParam holds for a word that is one quoted expansion of one of names.
func isQuotedParam(word *syntax.Word, names ...string) bool {
	if len(word.Parts) != one {
		return false
	}

	quoted, ok := word.Parts[first].(*syntax.DblQuoted)

	return ok && len(quoted.Parts) == one && isParam(quoted.Parts[first], names...)
}

func isParam(p syntax.WordPart, names ...string) bool {
	e, ok := p.(*syntax.ParamExp)

	return ok && e.Param != nil && slices.Contains(names, e.Param.Value)
}

var transcript = regexp.MustCompile(`^_hi_(show_transcript|show_target|dump_log)`)

func isTranscript(c *syntax.CallExpr) bool { return transcript.MatchString(arg(c, nameWord)) }

func isRed(w *syntax.Word) bool { return isQuotedParam(w, "RED", "BRRED") }

func isRedLine(c *syntax.CallExpr) bool {
	return arg(c, nameWord) == "_hi_cecho" && slices.ContainsFunc(c.Args, isRed)
}

// loneFailures is every function that prints a failure in red with no
// transcript, target listing, or log beside it.
func (s script) loneFailures() []slip {
	var out []slip

	for _, fn := range s.functions() {
		if !calls(fn.Body, isTranscript) {
			out = append(out, s.firstRed(fn)...)
		}
	}

	return out
}

// firstRed is the first failure a function prints in red, if any.
func (s script) firstRed(decl *syntax.FuncDecl) []slip {
	var out []slip

	find(decl.Body, func(node syntax.Node) bool {
		call, ok := node.(*syntax.CallExpr)
		if !ok || !isRedLine(call) {
			return false
		}

		out = append(out, s.slip(decl.Name.Value, kindTranscript, call))

		return true
	})

	return out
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

		suite, err := parseScript(rel, src)
		if err != nil {
			return nil, err
		}

		out = append(out, suite)
	}

	return out, nil
}

// A caseScan is one scan of checkCaseReasons, the suites it reads (all where
// in is ""), and its rows.
type caseScan struct {
	scan            func(script) []slip
	in              string
	ok, what, label string
}

func caseScans(suites int) []caseScan {
	return []caseScan{
		{
			script.silentArms, "",
			fmt.Sprintf("every failing arm of %d suites' cases says why", suites),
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
	}
}

func (c caseScan) findings(suites []script) []finding {
	var bad []finding

	for _, suite := range suites {
		if c.in != "" && path.Dir(suite.name) != c.in {
			continue
		}

		for _, sl := range c.scan(suite) {
			bad = append(bad, c.row(sl))
		}
	}

	return bad
}

func (c caseScan) row(sl slip) finding {
	return sighting(
		fmt.Sprintf("%s:%d: %s - %s|%s|%s", sl.file, sl.line, c.what, sl.fn, sl.kind, sl.text),
		fmt.Sprintf("case reasons: %s:%d %s (%s) - %s", sl.file, sl.line, sl.fn, sl.kind, c.label),
	)
}

func checkCaseReasons(src *tree, rep *report) error {
	suites, err := src.suites()
	if err != nil {
		return err
	}

	for _, scan := range caseScans(len(suites)) {
		rep.check(scan.ok, scan.findings(suites)...)
	}

	return nil
}

var (
	helperName = regexp.MustCompile(`^_hi_[a-z0-9_]+$`)
	helperDef  = regexp.MustCompile(
		`function (_hi_[a-z0-9_]+)|(?:^|[^A-Za-z0-9_])(_hi_[a-z0-9_]+)\(\)`)
	prefixed = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*=`)
)

// subjects is every _hi_* a script negates or hands a reporter to run.
func (s script) subjects() []string {
	var out []string

	syntax.Walk(s.file, func(node syntax.Node) bool {
		if name := subject(node); helperName.MatchString(name) {
			out = append(out, name)
		}

		return true
	})

	return out
}

// subject is the command node negates, or the one it hands a reporter to
// run, or "".
func subject(node syntax.Node) string {
	switch node := node.(type) {
	case *syntax.Stmt:
		if node.Negated {
			return arg(callOf(node), nameWord)
		}

		return ""
	case *syntax.CallExpr:
		return reported(node)
	default:
		return ""
	}
}

// reported is the command a reporter runs: its first word past the expected
// value that is no VAR= prefix, or "".
func reported(call *syntax.CallExpr) string {
	runners := []string{"_hi_prints", "_hi_var_is", "_hi_says", "_hi_refused"}
	if !slices.Contains(runners, arg(call, nameWord)) {
		return ""
	}

	for idx := secondArg; idx < len(call.Args); idx++ {
		if word, _ := literal(call.Args[idx]); !prefixed.MatchString(word) {
			return arg(call, idx)
		}
	}

	return ""
}

// helpers is every _hi_* function the tree defines, matched as text.
func (t *tree) helpers() map[string]bool {
	defined := map[string]bool{}
	files := t.under("hi.sh", "load.sh", "common", "scripts", "tests", "packaging")

	for _, h := range t.grep(helperDef, files) {
		for _, m := range helperDef.FindAllStringSubmatch(h.text, every) {
			defined[m[group]+m[secondGroup]] = true
		}
	}

	return defined
}

// undefined is every subject of the suites that defined lacks.
func undefined(suites []script, defined map[string]bool) map[string]bool {
	missing := map[string]bool{}

	for _, suite := range suites {
		for _, name := range suite.subjects() {
			if !defined[name] {
				missing[name] = true
			}
		}
	}

	return missing
}

// checkCaseSubjects: a negated helper passes on a name nothing defines (`! f`
// is true at exit 127), so every one a case negates or reports through has to
// be defined somewhere. The definitions are matched as text: a stub's is in a
// fixture's quotes, and some files are another shell's.
func checkCaseSubjects(src *tree, rep *report) error {
	suites, err := src.suites()
	if err != nil {
		return err
	}

	missing := undefined(suites, src.helpers())

	bad := make([]finding, none, len(missing))
	for _, name := range sortedKeys(missing) {
		bad = append(bad, sighting("a case runs "+name+", which nothing defines",
			"case subjects: "+name+" is defined nowhere, so the case passes"))
	}

	rep.check("every helper a case negates or reports through is defined", bad...)

	return nil
}
