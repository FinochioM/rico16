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