package script

import "core:fmt"

Node_Kind :: enum u8 {
	Leaf, Block,
	Expr, Chain, Paren, Field, Index, Method, Call, Function, Table, Pair,
	Local, Assign, Do, While, Repeat, If, For, Return, Jump,
	Update, Short_If, Continue,
	If_Value, Param, Text,
}

Node :: struct {
	kind: Node_Kind,
	tok: Token,
	kids: [dynamic]^Node,
	continues: bool,
}

Parser :: struct {
	lx: Lexer,
	tok: Token,
	ahead: Token,
	depth: int,
	err: string,
	err_line: int,
	loop: ^Node,
	stop_line: int,
	held: Token,
	fn_is_name: bool,
}

MAX_DEPTH :: 200

BLOCK_END :: bit_set[Kind]{.Eof, .End, .Else, .Elseif, .Until}
UNARY :: bit_set[Kind]{.Not, .Sub, .Len, .Tilde}
BINARY :: bit_set[Kind]{
	.And, .Or, .Concat,
	.Equal, .Not_Equal, .Less_Equal, .More_Equal, .Less, .More,
	.Floor, .Shift_Left, .Shift_Right,
	.Add, .Sub, .Mul, .Div, .Mod, .Pow, .Amp, .Tilde, .Pipe,
	.Equal, .Not_Equal, .Bang_Equal, .Less_Equal, .More_Equal, .Less, .More,
}
UPDATE :: bit_set[Kind]{
	.Add_Set, .Sub_Set, .Mul_Set, .Div_Set, .Mod_Set, .Floor_Set, .Concat_Set,
}

parse :: proc(p: ^Parser, src: string) -> ^Node {
	p^ = {lx = lexer(src), fn_is_name = has_fn_name(src)}
	advance(p)
	advance(p)

	root := block(p)
	if p.tok.kind != .Eof {
		fail(p, fmt.tprintf("'%s' has nothing to close", p.tok.text))
	}
	return root
}

@(private)
advance :: proc(p: ^Parser) {
	p.tok = p.ahead
	p.ahead = next(&p.lx)

	if p.stop_line != 0 && p.tok.line > p.stop_line {
		p.held = p.tok
		p.tok = {.Eof, "", p.stop_line}
		return
	}

	if p.tok.kind == .Error {
		fail(p, p.tok.text)
	}
}

@(private)
fail :: proc(p: ^Parser, msg: string, line := 0) {
	if p.err == "" {
		p.err = msg
		p.err_line = line if line != 0 else p.tok.line
	}

	p.lx.src = ""
	p.lx.at = 0
	p.tok = {.Eof, "", p.err_line}
	p.ahead = p.tok
}

@(private)
node :: proc(kind: Node_Kind, tok: Token) -> ^Node {
	n := new(Node, context.temp_allocator)
	n.kind = kind
	n.tok = tok
	n.kids.allocator = context.temp_allocator
	return n
}

@(private)
keep :: proc(p: ^Parser, n: ^Node) {
	append(&n.kids, node(.Leaf, p.tok))
	advance(p)
}

@(private)
keep_if :: proc(p: ^Parser, n: ^Node, kind: Kind) -> bool {
	if p.tok.kind != kind {
		return false
	}
	keep(p, n)
	return true
}

@(private)
expect :: proc(p: ^Parser, n: ^Node, kind: Kind) {
	if keep_if(p, n, kind) {
		return
	}

	want := "a name" if kind == .Name else fmt.tprintf("'%s'", SPELLING[kind])
	got := fmt.tprintf("'%s'", p.tok.text)
	if p.tok.kind == .Eof {
		got = "the end of the line" if p.stop_line != 0 else "the end of the cart"
	}

	if n.tok.line != p.tok.line {
		fail(p, fmt.tprintf("expected %s for the '%s' on line %d, got %s", want, n.tok.text, n.tok.line, got))
	} else {
		fail(p, fmt.tprintf("expected %s, got %s", want, got))
	}
}

@(private)
enter :: proc(p: ^Parser) -> bool {
	p.depth += 1
	if p.depth > MAX_DEPTH {
		fail(p, "too many things inside each other")
		return false
	}
	return true
}

@(private)
block :: proc(p: ^Parser) -> ^Node {
	n := node(.Block, p.tok)
	for !(p.tok.kind in BLOCK_END) {
		append(&n.kids, statement(p))
	}
	return n
}

@(private)
statement :: proc(p: ^Parser) -> ^Node {
	n := node(.Leaf, p.tok)

	defer p.depth -= 1
	if !enter(p) {
		return n
	}

	#partial switch p.tok.kind {
	case .Semicolon:
		advance(p)

	case .If:
		n.kind = .If
		keep(p, n)
		cond := expr(p)
		append(&n.kids, cond)
		if in_parens(cond) && p.tok.line == last_line(cond) && p.tok.kind != .Then && p.tok.kind not_in BLOCK_END {
			n.kind = .Short_If
			short_blocks(p, n)
			break
		}
		expect(p, n, .Then)
		append(&n.kids, block(p))
		for keep_if(p, n, .Elseif) {
			append(&n.kids, expr(p))
			expect(p, n, .Then)
			append(&n.kids, block(p))
		}
		if keep_if(p, n, .Else) {
			append(&n.kids, block(p))
		}
		expect(p, n, .End)

	case .While:
		n.kind = .While
		keep(p, n)
		append(&n.kids, expr(p))
		expect(p, n, .Do)
		loop_block(p, n)
		expect(p, n, .End)

	case .Repeat:
		n.kind = .Repeat
		keep(p, n)
		loop_block(p, n)
		expect(p, n, .Until)
		append(&n.kids, expr(p))

	case .Do:
		n.kind = .Do
		keep(p, n)
		append(&n.kids, block(p))
		expect(p, n, .End)

	case .For:
		n.kind = .For
		keep(p, n)
		expect(p, n, .Name)
		for keep_if(p, n, .Comma) {
			expect(p, n, .Name)
		}
		if !keep_if(p, n, .In) {
			expect(p, n, .Set)
		}
		expr_list(p, n)
		expect(p, n, .Do)
		loop_block(p, n)
		expect(p, n, .End)

	case .Function:
		n.kind = .Function
		keep(p, n)
		expect(p, n, .Name)
		for keep_if(p, n, .Dot) {
			expect(p, n, .Name)
		}
		if keep_if(p, n, .Colon) {
			expect(p, n, .Name)
		}
		function_body(p, n)

	case .Local:
		n.kind = .Local
		keep(p, n)
		if p.tok.kind == .Function {
			n.kind = .Function
			n.tok = p.tok
			keep(p, n)
			expect(p, n, .Name)
			function_body(p, n)
			break
		}

		local_name(p, n)
		for keep_if(p, n, .Comma) {
			local_name(p, n)
		}
		if keep_if(p, n, .Set) {
			expr_list(p, n)
		}

	case .Return:
		n.kind = .Return
		keep(p, n)
		if p.tok.kind not_in BLOCK_END && p.tok.kind != .Semicolon {
			expr_list(p, n)
		}

	case .Break:
		n.kind = .Jump
		keep(p, n)

	case .Goto:
		n.kind = .Jump
		keep(p, n)
		expect(p, n, .Name)

	case .Label:
		n.kind = .Jump
		keep(p, n)
		expect(p, n, .Name)
		expect(p, n, .Label)

	case .Name, .Paren_Open:
		if p.tok.text == "const" && p.ahead.kind == .Name {
			n.kind = .Local
			p.tok.text = "local"
			keep(p, n)
			const_name(p, n)
			for keep_if(p, n, .Comma) {
				const_name(p, n)
			}
			expect(p, n, .Set)
			expr_list(p, n)
			break
		}

		first := chain(p)
		last := first.kids[len(first.kids) - 1]

		if p.tok.kind in UPDATE {
			if last.kind != .Leaf && last.kind != .Field && last.kind != .Index {
				fail(p, fmt.tprintf("'%s' needs a variable on its left", p.tok.text))
			}
			n.kind = .Update
			append(&n.kids, first)
			keep(p, n)
			append(&n.kids, expr(p))
			break
		}

		if p.tok.kind != .Set && p.tok.kind != .Comma {
			if last.kind == .Call {
				return first
			}
			if last.kind != .Leaf || last.tok.text != "continue" {
				fail(p, "this needs an '=' or a call", last.tok.line)
				return first
			}
			if p.loop == nil {
				fail(p, "'continue' only works inside a loop", last.tok.line)
				return first
			}
			n.kind = .Continue
			p.loop.continues = true
			break
		}

		n.kind = .Assign
		append(&n.kids, first)
		for keep_if(p, n, .Comma) {
			append(&n.kids, chain(p))
		}
		expect(p, n, .Set)
		expr_list(p, n)

	case:
		fail(p, fmt.tprintf("a line can't start with '%s'", p.tok.text))
	}

	return n
}

@(private)
local_name :: proc(p: ^Parser, n: ^Node) {
	expect(p, n, .Name)
	if keep_if(p, n, .Less) {
		expect(p, n, .Name)
		expect(p, n, .More)
	}
}

@(private)
function_body :: proc(p: ^Parser, n: ^Node) {
	expect(p, n, .Paren_Open)
	if p.tok.kind != .Paren_Close {
		for !keep_if(p, n, .Dots) {
			param := node(.Param, p.tok)
			expect(p, param, .Name)
			if keep_if(p, param, .Set) {
				append(&param.kids, expr(p))
			}
			append(&n.kids, param)
			if !keep_if(p, n, .Comma) {
				break
			}
		}
	}
	expect(p, n, .Paren_Close)

	outer := p.loop
	p.loop = nil
	append(&n.kids, block(p))
	p.loop = outer

	expect(p, n, .End)
}

@(private)
expr_list :: proc(p: ^Parser, n: ^Node) {
	append(&n.kids, expr(p))
	for keep_if(p, n, .Comma) {
		append(&n.kids, expr(p))
	}
}

@(private)
expr :: proc(p: ^Parser) -> ^Node {
	n := node(.Expr, p.tok)

	defer p.depth -= 1
	if !enter(p) {
		return n
	}

	for {
		for (p.tok.kind in UNARY) {
			keep(p, n)
		}
		operand(p, n)

		if p.tok.kind not_in BINARY {
			return n
		}
		keep(p, n)
	}
}

@(private)
operand :: proc(p: ^Parser, n: ^Node) {
	if p.tok.text == "fn" && p.ahead.kind == .Paren_Open && !p.fn_is_name {
		p.tok.kind = .Function
		p.tok.text = "function"
	}

	#partial switch p.tok.kind {
	case .Number, .String, .Nil, .True, .False, .Dots:
		keep(p, n)
	case .Name, .Paren_Open:
		append(&n.kids, chain(p))
	case .Brace_Open:
		append(&n.kids, table(p))
	case .Function:
		f := node(.Function, p.tok)
		keep(p, f)
		function_body(p, f)
		append(&n.kids, f)
	case .If:
		append(&n.kids, if_value(p))
	case .Text:
		append(&n.kids, text(p))
	case .Eof:
		fail(p, "a value is missing here")
	case:
		fail(p, fmt.tprintf("expected a value, got '%s'", p.tok.text))
	}
}

@(private)
chain :: proc(p: ^Parser) -> ^Node {
	n := node(.Chain, p.tok)

	if p.tok.kind == .Paren_Open {
		in_paren := node(.Paren, p.tok)
		keep(p, in_paren)
		append(&in_paren.kids, expr(p))
		expect(p, in_paren, .Paren_Close)
		append(&n.kids, in_paren)
	} else {
		expect(p, n, .Name)
	}

	for {
		link := node(.Field, p.tok)

		#partial switch p.tok.kind {
		case .Dot:
			keep(p, link)
			expect(p, link, .Name)
		case .Bracket_Open:
			link.kind = .Index
			keep(p, link)
			append(&link.kids, expr(p))
			expect(p, link, .Bracket_Close)
		case .Colon:
			link.kind = .Method
			keep(p, link)
			expect(p, link, .Name)
		case .Paren_Open:
			link.kind = .Call
			keep(p, link)
			if p.tok.kind != .Paren_Close {
				expr_list(p, link)
			}
			expect(p, link, .Paren_Close)
		case .String:
			link.kind = .Call
			keep(p, link)
		case .Brace_Open:
			link.kind = .Call
			append(&link.kids, table(p))
		case:
			return n
		}

		append(&n.kids, link)
	}
}

@(private)
table :: proc(p: ^Parser) -> ^Node {
	n := node(.Table, p.tok)
	keep(p, n)

	for p.tok.kind != .Brace_Close && p.tok.kind != .Eof {
		if p.tok.kind == .Bracket_Open {
			pair := node(.Pair, p.tok)
			keep(p, pair)
			append(&pair.kids, expr(p))
			expect(p, pair, .Bracket_Close)
			expect(p, pair, .Set)
			append(&pair.kids, expr(p))
			append(&n.kids, pair)
		} else if p.tok.kind == .Name && p.ahead.kind == .Set {
			pair := node(.Pair, p.tok)
			keep(p, pair)
			keep(p, pair)
			append(&pair.kids, expr(p))
			append(&n.kids, pair)
		} else {
			append(&n.kids, expr(p))
		}

		if !keep_if(p, n, .Comma) && !keep_if(p, n, .Semicolon) {
			break
		}
	}

	expect(p, n, .Brace_Close)
	return n
}

@(private)
in_parens :: proc(n: ^Node) -> bool {
	if len(n.kids) != 1 || n.kids[0].kind != .Chain {
		return false
	}
	c := n.kids[0]
	return len(c.kids) == 1 && c.kids[0].kind == .Paren
}

@(private)
last_line :: proc(n: ^Node) -> int {
	if len(n.kids) == 0 {
		return n.tok.line
	}
	return last_line(n.kids[len(n.kids) - 1])
}

@(private)
short_blocks :: proc(p: ^Parser, n: ^Node) {
	first := p.stop_line == 0
	if first {
		p.stop_line = p.tok.line
		p.held = {}
	}

	append(&n.kids, block(p))
	if keep_if(p, n, .Else) {
		if p.tok.kind == .Eof {
			fail(p, "put something after 'else' on the same line")
		}
		append(&n.kids, block(p))
	}

	if first {
		p.stop_line = 0
		if p.err == "" && p.held.kind != .Eof {
			p.tok = p.held
			if p.tok.kind == .Error {
				fail(p, p.tok.text)
			}
		}
	}
}

@(private)
loop_block :: proc(p: ^Parser, n: ^Node) {
	outer := p.loop
	p.loop = n
	append(&n.kids, block(p))
	p.loop = outer
}

@(private)
has_fn_name :: proc(src: string) -> bool {
	lx := lexer(src)
	last: Token
	tok := next(&lx)

	for tok.kind != .Eof {
		ahead := next(&lx)
		if tok.text == "fn" && last.kind != .Dot && last.kind != .Colon {
			if last.kind == .Function || ahead.kind != .Paren_Open {
				return true
			}
		}
		last = tok
		tok = ahead
	}
	return false
}

@(private)
const_name :: proc(p: ^Parser, n: ^Node) {
	expect(p, n, .Name)
	append(&n.kids, node(.Leaf, {.Name, "<const>", p.tok.line}))
}

@(private)
if_value :: proc(p: ^Parser) -> ^Node {
	n := node(.If_Value, p.tok)

	for keep_if(p, n, .If) || keep_if(p, n, .Elseif) {
		append(&n.kids, expr(p))
		expect(p, n, .Then)
		append(&n.kids, expr(p))
	}
	expect(p, n, .Else)
	append(&n.kids, expr(p))
	return n
}

@(private)
text :: proc(p: ^Parser) -> ^Node {
	n := node(.Text, p.tok)

	for {
		piece := p.tok.text
		keep(p, n)
		if piece[len(piece) - 1] == '`' {
			return n
		}

		append(&n.kids, expr(p))
		if p.tok.kind != .Text || p.tok.text[0] != '}' {
			fail(p, "a '{' in this text never closes", n.tok.line)
			return n
		}
	}
}