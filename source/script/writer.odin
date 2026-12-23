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
	if n.kind == .Leaf {
		write_token(w, n.tok)
	}
	for kid in n.kids {
		write(w, kid)
	}
}

@(private)
write_token :: proc(w: ^Writer, tok: Token) {
	for w.line < tok.line {
		strings.write_byte(&w.sb, '\n')
		w.line += 1
	}

	strings.write_string(&w.sb, tok.text)
	strings.write_byte(&w.sb, ' ')
	w.line += strings.count(tok.text, "\n")
}