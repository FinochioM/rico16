package script

import "core:fmt"
import "core:slice"

Names :: struct {
	set: [dynamic]string,
	reads: [dynamic]Token,
}

MAX_TYPOS :: 3

check_names :: proc(src: string, known: []string) -> []string {
	p: Parser
	root := parse(&p, src)
	if p.err != "" {
		return nil
	}

	names: Names
	names.set.allocator = context.temp_allocator
	names.reads.allocator = context.temp_allocator
	append(&names.set, ..known)
	collect(&names, root)

	typos := make([dynamic]string, context.temp_allocator)
	for tok in names.reads {
		if tok.text == "_G" || tok.text == "_ENV" || tok.text == "load" {
			return nil
		}
		if slice.contains(names.set[:], tok.text) {
			continue
		}
		append(&names.set, tok.text)

		if len(typos) == MAX_TYPOS {
			continue
		}
		msg := fmt.tprintf("%s: '%s' is never set", line_name(src, tok.line), tok.text)
		if like := closest(names.set[:len(names.set) - 1], tok.text); like != "" {
			msg = fmt.tprintf("%s, did you mean '%s'?", msg, like)
		}
		append(&typos, msg)
	}
	return typos[:]
}

@(private)
collect :: proc(names: ^Names, n: ^Node) {
	#partial switch n.kind {
	case .Chain:
		if n.kids[0].kind == .Leaf {
			append(&names.reads, n.kids[0].tok)
		}
	case .Local, .For, .Param:
		for kid in n.kids {
			if kid.kind == .Leaf && kid.tok.kind == .Name {
				append(&names.set, kid.tok.text)
			}
		}
	case .Function:
		collect_function_name(names, n)
	}

	values := n.kind != .Assign
	for kid in n.kids {
		if kid.kind == .Leaf && kid.tok.kind == .Set {
			values = true
		}
		if !values && kid.kind == .Chain && len(kid.kids) == 1 && kid.kids[0].kind == .Leaf {
			append(&names.set, kid.kids[0].tok.text)
			continue
		}
		collect(names, kid)
	}
}

@(private)
collect_function_name :: proc(names: ^Names, n: ^Node) {
	first := true
	for kid, i in n.kids {
		if kid.kind != .Leaf {
			continue
		}
		if kid.tok.kind == .Colon {
			append(&names.set, "self")
		}
		if kid.tok.kind == .Name && first {
			first = false
			next_kind := n.kids[i + 1].tok.kind
			if next_kind == .Dot || next_kind == .Colon {
				append(&names.reads, kid.tok)
			} else {
				append(&names.set, kid.tok.text)
			}
		}
	}
}

@(private)
closest :: proc(names: []string, word: string) -> string {
	if len(word) < 3 {
		return ""
	}

	best := ""
	best_distance := 2 if len(word) <= 4 else 3

	for name in names {
		d := distance(name, word)
		if d < best_distance {
			best, best_distance = name, d
		}
	}
	return best
}

@(private)
distance :: proc(a, b: string) -> int {
	row: [32]int
	if len(a) >= len(row) || len(b) >= len(row) {
		return len(row)
	}

	for j in 0 ..= len(b) {
		row[j] = j
	}

	for i in 1 ..= len(a) {
		corner := row[0]
		row[0] = i
		for j in 1 ..= len(b) {
			old := row[j]
			change := 0 if a[i - 1] == b[j - 1] else 1
			row[j] = min(row[j] + 1, row[j - 1] + 1, corner + change)
			corner = old
		}
	}
	return row[len(b)]
}