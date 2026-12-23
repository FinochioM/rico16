package script

import "core:fmt"

Node_Kind :: enum u8 {
	Leaf, Block,
	Expr, Chain, Paren, Field, Index, Method, Call, Function, Table, Pair,
	Local, Assign, Do, While, Repeat, If, For, Return, Jump,
}

Node :: struct {
	kind: Node_Kind,
	tok: Token,
	kids: [dynamic]^Node,
}

Parser :: struct {
	lx: Lexer,
	tok: Token,
	ahead: Token,
	depth: int,
	err: string,
	err_line: int,
}

MAX_DEPTH :: 200

BLOCK_END :: bit_set[Kind]{.Eof, .End, .Else, .Elseif, .Until}
UNARY :: bit_set[Kind]{.Not, .Sub, .Len, .Tilde}
BINARY :: bit_set[Kind]{
	.And, .Or, .Concat,
	.Equal, .Not_Equal, .Less_Equal, .More_Equal, .Less, .More,
	.Floor, .Shift_Left, .Shift_Right,
	.Add, .Sub, .Mul, .Div, .Mod, .Pow, .Amp, .Tilde, .Pipe,
}

parse :: proc(p: ^Parser, src: string) -> ^Node {
	p^ = {lx = lexer(src)}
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

	if p.tok.kind == .Error {
		fail(p, p.tok.text)
	}
}

@(private)
fail :: proc(p: ^Parser, msg: string) {
	if p.err == "" {
		p.err = msg
		p.err_line = p.tok.line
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
	got := "the end of the cart" if p.tok.kind == .Eof else fmt.tprintf("'%s'", p.tok.text)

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
		append(&n.kids, expr(p))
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
		append(&n.kids, block(p))
		expect(p, n, .End)

	case .Repeat:
		n.kind = .Repeat
		keep(p, n)
		append(&n.kids, block(p))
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
		append(&n.kids, block(p))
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
		first := chain(p)
		if p.tok.kind != .Set && p.tok.kind != .Comma {
			last := first.kids[len(first.kids) - 1]
			if p.err == "" && last.kind != .Call {
				fail(p, "this needs an '=' or a call")
			}
			return first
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
			expect(p, n, .Name)
			if !keep_if(p, n, .Comma) {
				break
			}
		}
	}
	expect(p, n, .Paren_Close)
	append(&n.kids, block(p))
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
	case .Eof:
		fail(p, "the cart ends where a value should be")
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