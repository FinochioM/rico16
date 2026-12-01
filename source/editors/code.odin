package editors

import "core:slice"
import "core:strings"
import "rico16:rico"

// placeholder
CODE_TEXT :: 4
KEYWORD :: 11
NUMBER :: 14
STRING :: 9
COMMENT :: 3

MARGIN :: 3

KEYWORDS := [?]string {
	"and", "break", "do", "else", "elseif", "end", "false", "for",
	"function", "goto", "if", "in", "local", "nil", "not", "or",
	"repeat", "return", "then", "true", "until", "while",
}

Code_Editor :: struct {
	text: [dynamic]u8,
	lines: [dynamic]int,
	cursor: int,
	want_x: int,
	top: int,
	left: int,
	changed: bool,
}

set_code :: proc(ed: ^Editors, code: string) {
	ce := &ed.code

	clear(&ce.text)
	append(&ce.text, code)

	ce.cursor = 0
	ce.want_x = 0
	ce.top = 0
	ce.left = 0
	ce.changed = false

	index_lines(ce)
}

code_destroy :: proc(ce: ^Code_Editor) {
	delete(ce.text)
	delete(ce.lines)
}

@(private)
index_lines :: proc(ce: ^Code_Editor) {
	clear(&ce.lines)
	append(&ce.lines, 0)

	for ch, i in ce.text {
		if ch == '\n' {
			append(&ce.lines, i + 1)
		}
	}
}

@(private)
line_of :: proc(ce: ^Code_Editor, pos: int) -> int {
	l := 0
	for l + 1 < len(ce.lines) && ce.lines[l + 1] <= pos {
		l += 1
	}

	return l
}

@(private)
line_end :: proc(ce: ^Code_Editor, l: int) -> int {
	if l + 1 < len(ce.lines) {
		return ce.lines[l + 1] - 1
	}

	return len(ce.text)
}

@(private)
char_w :: proc(mem: ^rico.Memory, ch: u8) -> int {
	if ch == '\t' {
		return 2 * (rico.SPACE_WIDTH + 1)
	}

	c := ch
	if c > 127 || mem.font[c].width == 0 {
		c = '?'
	}

	return mem.font[c].width + 1
}

// pixel x of pos inside its line
@(private)
x_of :: proc(mem: ^rico.Memory, ce: ^Code_Editor, pos: int) -> int {
	x := 0
	for ch in ce.text[ce.lines[line_of(ce, pos)]:pos] {
		x += char_w(mem, ch)
	}

	return x
}

@(private)
pos_at_x :: proc(mem: ^rico.Memory, ce: ^Code_Editor, l, x: int) -> int {
	pos := ce.lines[l]
	end := line_end(ce, l)
	cx := 0

	for pos < end {
		cw := char_w(mem, ce.text[pos])
		if cx + cw / 2 >= x {
			break
		}
		cx += cw
		pos += 1
	}

	return pos
}

@(private)
code_rows :: proc(mem: ^rico.Memory) -> int {
	_, h := rico.screen_size(mem)
	return (h - 2 * BAR_H - 2) / rico.LINE_HEIGHT
}

@(private)
insert :: proc(ce: ^Code_Editor, s: string) {
	inject_at(&ce.text, ce.cursor, s)
	ce.cursor += len(s)
	ce.changed = true
	index_lines(ce)
}

@(private)
remove :: proc(ce: ^Code_Editor, pos: int) {
	ordered_remove(&ce.text, pos)
	ce.changed = true
	index_lines(ce)
}

@(private)
code_update :: proc(ed: ^Editors, input: Input) {
	ce := &ed.code
	mem := ed.mem
	k := input.keys
	ctrl := .Ctrl in input.mods
	rows := code_rows(mem)

	for ch in input.typed {
		if ch >= ' ' && ch <= '~' {
			buf := [1]u8{u8(ch)}
			insert(ce, string(buf[:]))
		}
	}

	if .Enter in k {
		start := ce.lines[line_of(ce, ce.cursor)]
		end := start
		for end < ce.cursor && (ce.text[end] == ' ' || ce.text[end] == '\t') {
			end += 1
		}

		indent := strings.clone(string(ce.text[start:end]), context.temp_allocator)
		insert(ce, "\n")
		insert(ce, indent)
	}

	if .Tab in k {
		insert(ce, "  ")
	}

	if .Backspace in k && ce.cursor > 0 {
		ce.cursor -= 1
		remove(ce, ce.cursor)
	}

	if .Delete in k && ce.cursor < len(ce.text) {
		remove(ce, ce.cursor)
	}

	if .Left in k && ce.cursor > 0 {
		ce.cursor -= 1
	}

	if .Right in k && ce.cursor < len(ce.text) {
		ce.cursor += 1
	}

	if .Home in k {
		ce.cursor = 0 if ctrl else ce.lines[line_of(ce, ce.cursor)]
	}

	if .End in k {
		ce.cursor = len(ce.text) if ctrl else line_end(ce, line_of(ce, ce.cursor))
	}

	step := 0
	if .Up in k {step -= 1}
	if .Down in k {step += 1}
	if .Page_Up in k {step -= rows}
	if .Page_Down in k {step += rows}

	if step != 0 {
		l := clamp(line_of(ce, ce.cursor) + step, 0, len(ce.lines) - 1)
		ce.cursor = pos_at_x(mem, ce, l, ce.want_x)
	} else if k != {} || input.typed != "" {
		ce.want_x = x_of(mem, ce, ce.cursor)
	}

	if k != {} || input.typed != "" {
		scroll_to_cursor(mem, ce)
	}

	m := ed.mouse
	_, h := rico.screen_size(mem)

	if .Left in m.buttons && m.y >= BAR_H && m.y < h - BAR_H {
		l := clamp(ce.top + (m.y - BAR_H - 1) / rico.LINE_HEIGHT, 0, len(ce.lines) - 1)
		ce.cursor = pos_at_x(mem, ce, l, m.x - MARGIN + ce.left)
		ce.want_x = x_of(mem, ce, ce.cursor)
		ed.blink = 0
	}

	if m.wheel != 0 {
		ce.top = clamp(ce.top - m.wheel * 3, 0, len(ce.lines) - 1)
	}
}

@(private)
scroll_to_cursor :: proc(mem: ^rico.Memory, ce: ^Code_Editor) {
	rows := code_rows(mem)
	w, _ := rico.screen_size(mem)

	l := line_of(ce, ce.cursor)
	if l < ce.top {
		ce.top = l
	}
	if l >= ce.top + rows {
		ce.top = l - rows + 1
	}

	x := x_of(mem, ce, ce.cursor)
	if x < ce.left {
		ce.left = max(x - 32, 0)
	}
	if x > ce.left + w - 2 * MARGIN {
		ce.left = x - w + 32
	}
}

@(private)
code_draw :: proc(ed: ^Editors) {
	ce := &ed.code
	mem := ed.mem
	rows := code_rows(mem)

	for i in 0..<rows {
		l := ce.top + i
		if l >= len(ce.lines) {
			break
		}

		y := BAR_H + 2 + i * rico.LINE_HEIGHT
		draw_code_line(mem, string(ce.text[ce.lines[l]:line_end(ce, l)]), MARGIN - ce.left, y)
	}

	cl := line_of(ce, ce.cursor)
	if ed.blink / 20 % 2 == 0 && cl >= ce.top && cl < ce.top + rows {
		x := MARGIN - ce.left + x_of(mem, ce, ce.cursor) - 1
		y := BAR_H + 2 + (cl - ce.top) * rico.LINE_HEIGHT
		rico.rectfill(mem, x, y - 1, x, y + 5, ACCENT)
	}
}

@(private)
is_digit :: proc(ch: u8) -> bool {
	return ch >= '0' && ch <= '9'
}

@(private)
is_name :: proc(ch: u8) -> bool {
	return ch == '_' || is_digit(ch) || (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

@(private)
draw_code_line :: proc(mem: ^rico.Memory, s: string, x, y: int) {
	cx := x
	i := 0

	for i < len(s) {
		ch := s[i]
		j := i + 1
		col: u8 = CODE_TEXT

		switch {
		case ch == '-' && j < len(s) && s[j] == '-':
			j = len(s)
			col = COMMENT
		case ch == '"' || ch == '\'':
			for j < len(s) && s[j] != ch {
				if s[j] == '\\' {
					j += 1
				}
				j += 1
			}
			j = min(j + 1, len(s))
			col = STRING
		case is_digit(ch):
			for j < len(s) && (is_name(s[j]) || s[j] == '.') {
				j += 1
			}
			col = NUMBER
		case is_name(ch):
			for j < len(s) && is_name(s[j]) {
				j += 1
			}
			if slice.contains(KEYWORDS[:], s[i:j]) {
				col = KEYWORD
			}
		}

		for b in transmute([]u8)s[i:j] {
			if b != ' ' && b != '\t' {
				rico.glyph(mem, rune(b), cx, y, col)
			}
			cx += char_w(mem, b)
		}

		i = j
	}
}