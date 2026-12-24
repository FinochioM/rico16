package script

import "core:strings"

Writer :: struct {
	sb: strings.Builder,
	line: int,
}

compile :: proc(src: string, allocator := context.allocator) -> (out: string, err: string, line: int) {
	p: Parser
	root := parse(&p, src)
	if p.err != "" {
		return "", p.err, p.err_line
	}

	w := Writer{strings.builder_make(0, len(src) * 2, allocator), 1}
	write(&w, root)
	return strings.to_string(w.sb), "", 0
}

@(private)
write :: proc(w: ^Writer, n: ^Node) {
	#partial switch n.kind {
	case .Leaf:
		write_text(w, "~=" if n.tok.kind == .Bang_Equal else n.tok.text, n.tok.line)
		return
	case .Update:
		write_update(w, n)
		return
	case .Continue:
		write_text(w, "goto rico_continue ;", n.tok.line)
		return
	case .Short_If:
		write(w, n.kids[0])
		write(w, n.kids[1])
		write_text(w, "then")
		for kid in n.kids[2:] {
			write(w, kid)
		}
		write_text(w, "end")
		return
	case .Function:
		write_function(w, n)
		return
	case .If_Value:
		write_if_value(w, n)
		return
	case .Text:
		write_pieces(w, n)
		return
	}

	for kid in n.kids {
		if n.continues && kid.kind == .Block {
			write_loop_block(w, n, kid)
		} else {
			write(w, kid)
		}
	}
}

@(private)
write_loop_block :: proc(w: ^Writer, loop, body: ^Node) {
	if loop.kind == .Repeat {
		write(w, body)
	} else {
		write_text(w, "do")
		write(w, body)
		write_text(w, "end")
	}
	write_text(w, "::rico_continue::")
}

@(private)
write_update :: proc(w: ^Writer, n: ^Node) {
	target, op, value := n.kids[0], n.kids[1].tok, n.kids[2]
	sign := strings.trim_suffix(op.text, "=")

	if !has_call(target) {
		write(w, target)
		write_text(w, "=")
		write(w, target)
		write_text(w, sign, op.line)
		write_text(w, "(")
		write(w, value)
		write_text(w, ") ;")
		return
	}

	parts := target.kids[:]
	last := parts[len(parts) - 1]

	write_text(w, "do local rico_t , rico_k =")
	for kid in parts[:len(parts) - 1] {
		write(w, kid)
	}
	if last.kind == .Index {
		write_text(w, ",")
		write(w, last.kids[1])
	}
	write_text(w, ";")

	write_part(w, last)
	write_text(w, "=")
	write_part(w, last)
	write_text(w, sign, op.line)
	write_text(w, "(")
	write(w, value)
	write_text(w, ") end")
}

@(private)
write_part :: proc(w: ^Writer, last: ^Node) {
	if last.kind == .Index {
		write_text(w, "rico_t [ rico_k ]")
	} else {
		write_text(w, "rico_t")
		write(w, last)
	}
}

@(private)
has_call :: proc(n: ^Node) -> bool {
	if n.kind == .Call {
		return true
	}
	for kid in n.kids {
		if has_call(kid) {
			return true
		}
	}
	return false
}

@(private)
write_text :: proc(w: ^Writer, text: string, line := 0) {
	for w.line < line {
		strings.write_byte(&w.sb, '\n')
		w.line += 1
	}

	strings.write_string(&w.sb, text)
	strings.write_byte(&w.sb, ' ')
	w.line += strings.count(text, "\n")
}

@(private)
write_function :: proc(w: ^Writer, n: ^Node) {
	for kid in n.kids {
		if kid.kind == .Param {
			write(w, kid.kids[0])
			continue
		}

		if kid.kind == .Block {
			for param in n.kids {
				if param.kind == .Param && len(param.kids) == 3 {
					name := param.kids[0].tok.text
					write_text(w, "if")
					write_text(w, name)
					write_text(w, "== nil then")
					write_text(w, name)
					write_text(w, "=")
					write(w, param.kids[2])
					write_text(w, "end")
				}
			}
		}
		write(w, kid)
	}
}

TRUTHY :: bit_set[Kind]{
	.Number, .String, .True, .Concat,
	.Add, .Sub, .Mul, .Div, .Floor, .Mod, .Pow, .Len,
}
MAYBE_FALSE :: bit_set[Kind]{
	.And, .Or, .Not,
	.Equal, .Not_Equal, .Bang_Equal, .Less_Equal, .More_Equal, .Less, .More,
}

@(private)
is_truthy :: proc(n: ^Node) -> bool {
	truthy := false
	for kid in n.kids {
		if kid.kind == .Table || kid.kind == .Function || kid.kind == .Text {
			truthy = true
		}
		if kid.kind == .Leaf {
			if kid.tok.kind in MAYBE_FALSE {
				return false
			}
			if kid.tok.kind in TRUTHY {
				truthy = true
			}
		}
	}
	return truthy
}

@(private)
has_dots :: proc(n: ^Node) -> bool {
	if n.kind == .Function {
		return false
	}
	if n.kind == .Leaf {
		return n.tok.kind == .Dots
	}
	for kid in n.kids {
		if has_dots(kid) {
			return true
		}
	}
	return false
}

@(private)
write_if_value :: proc(w: ^Writer, n: ^Node) {
	last := n.kids[len(n.kids) - 1]

	all_truthy := true
	for i := 3; i < len(n.kids) - 1; i += 4 {
		if !is_truthy(n.kids[i]) {
			all_truthy = false
		}
	}

	if all_truthy {
		write_text(w, "(")
		for i := 1; i < len(n.kids) - 1; i += 4 {
			write_in_parens(w, n.kids[i])
			write_text(w, "and")
			write_in_parens(w, n.kids[i + 2])
			write_text(w, "or")
		}
		write_in_parens(w, last)
		write_text(w, ")")
		return
	}

	if len(n.kids) == 6 && is_truthy(last) && last_line(n) == n.tok.line {
		write_text(w, "( not")
		write_in_parens(w, n.kids[1])
		write_text(w, "and")
		write_in_parens(w, last)
		write_text(w, "or")
		write_in_parens(w, n.kids[3])
		write_text(w, ")")
		return
	}

	dots := "..." if has_dots(n) else ""
	write_text(w, "( ( function (")
	write_text(w, dots)
	write_text(w, ")")
	for kid, i in n.kids {
		if i % 4 == 3 || kid == last {
			write_text(w, "return")
			write_in_parens(w, kid)
		} else {
			write(w, kid)
		}
	}
	write_text(w, "end end ) (")
	write_text(w, dots)
	write_text(w, ") )")
}

@(private)
write_in_parens :: proc(w: ^Writer, n: ^Node) {
	write_text(w, "(")
	write(w, n)
	write_text(w, ")")
}

@(private)
write_pieces :: proc(w: ^Writer, n: ^Node) {
	write_text(w, "(")
	for kid, i in n.kids {
		if i % 2 == 1 {
			write_text(w, ".. tostring (")
			write_in_parens(w, kid)
			write_text(w, ")")
			continue
		}

		piece := kid.tok.text[1:len(kid.tok.text) - 1]
		if i > 0 && piece == "" {
			continue
		}
		if i > 0 {
			write_text(w, "..")
		}
		write_quoted(w, piece, kid.tok.line)
	}
	write_text(w, ")")
}

@(private)
write_quoted :: proc(w: ^Writer, s: string, line: int) {
	write_text(w, "", line)
	strings.write_byte(&w.sb, '"')

	for i := 0; i < len(s); i += 1 {
		if s[i] == '"' {
			strings.write_byte(&w.sb, '\\')
		}
		if s[i] == '\\' {
			i += 1
			if s[i] != '{' && s[i] != '}' && s[i] != '`' {
				strings.write_byte(&w.sb, '\\')
			}
		}
		strings.write_byte(&w.sb, s[i])
	}

	strings.write_string(&w.sb, "\" ")
	w.line += strings.count(s, "\n")
}