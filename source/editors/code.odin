package editors

import "core:slice"
import "core:strings"
import "rico16:platform"
import "rico16:rico"

CODE_TEXT :: 4
KEYWORD :: 11
NUMBER :: 14
STRING :: 9
COMMENT :: 6
API_CALL :: 15
FUNC :: 5
PUNCT :: 3
SELECTION :: 2

MARGIN :: 3
MAX_UNDO :: 100

KEYWORDS := [?]string {
	"and", "break", "do", "else", "elseif", "end", "false", "for",
	"function", "goto", "if", "in", "local", "nil", "not", "or",
	"repeat", "return", "then", "true", "until", "while",
	"const", "continue", "fn",
}

API_NAMES := [?]string {
	"cls", "pset", "pget", "line", "rect", "rectfill", "circ", "circfill",
	"print", "btn", "btnp", "spr", "sprx", "sset", "sget", "sprpal", "pal",
	"palt", "palset", "map", "mset", "mget", "mapsize", "camera", "mode7",
	"mode7line", "spoke", "speek", "sslot", "voice", "sfx", "echo", "fget",
	"fset", "t", "time", "clip", "stat", "dset", "dget",
	"add", "del", "all", "after", "every", "cancel",
	"mosaic", "blend", "tint", "mlook",
}

FENNEL_KEYWORDS := [?]string {
	"and", "case", "do", "each", "false", "fn", "for", "global", "if",
	"lambda", "let", "local", "match", "nil", "not", "or", "set", "true",
	"tset", "values", "var", "when", "while",
}

MOVE_KEYS :: platform.Keys{.Left, .Right, .Up, .Down, .Home, .End, .Page_Up, .Page_Down}
EDIT_KEYS :: platform.Keys{.Enter, .Tab, .Backspace, .Delete}

Snapshot :: struct {
	text: []u8,
	cursor: int,
}

Code_Editor :: struct {
	text: [dynamic]u8,
	lines: [dynamic]int,
	cursor: int,
	anchor: int, 
	want_x: int, 
	top: int, 
	left: int, 
	changed: bool, 
	undo: [dynamic]Snapshot,
	redo: [dynamic]Snapshot,
	typing: bool, 
	copied: [dynamic]u8,
	finding: bool,
	query: [dynamic]u8,
	tabs: [dynamic]Code_Tab,
	tab: int,
}

set_code :: proc(ed: ^Editors, code: string) {
	ce := &ed.code

	tabs_clear(ce)
	split_tabs(ce, code)
	take_out(ce, 0)

	ce.want_x = 0
	ce.changed = false
	ce.finding = false
	art_clear(&ed.sprite_undo)
	art_clear(&ed.map_undo)
	art_clear(&ed.sfx_undo)
}

code_destroy :: proc(ce: ^Code_Editor) {
	tabs_clear(ce)
	delete(ce.tabs)
	delete(ce.lines)
	delete(ce.copied)
	delete(ce.query)
}

@(private)
clear_snapshots :: proc(list: ^[dynamic]Snapshot) {
	for s in list {
		delete(s.text)
	}
	clear(list)
}

@(private)
snapshot :: proc(ce: ^Code_Editor) -> Snapshot {
	return {slice.clone(ce.text[:]), ce.cursor}
}

@(private)
push_undo :: proc(ce: ^Code_Editor) {
	if len(ce.undo) >= MAX_UNDO {
		delete(ce.undo[0].text)
		ordered_remove(&ce.undo, 0)
	}

	append(&ce.undo, snapshot(ce))
	clear_snapshots(&ce.redo)
}

@(private)
restore :: proc(ce: ^Code_Editor, from, to: ^[dynamic]Snapshot) {
	if len(from) == 0 {
		return
	}

	append(to, snapshot(ce))

	s := pop(from)
	defer delete(s.text)

	clear(&ce.text)
	append(&ce.text, ..s.text)
	ce.cursor = min(s.cursor, len(ce.text))
	ce.anchor = -1
	ce.typing = false
	ce.changed = true
	index_lines(ce)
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
selection :: proc(ce: ^Code_Editor) -> (lo, hi: int, ok: bool) {
	if ce.anchor < 0 || ce.anchor == ce.cursor {
		return
	}

	return min(ce.anchor, ce.cursor), max(ce.anchor, ce.cursor), true
}

@(private)
delete_selection :: proc(ce: ^Code_Editor) -> bool {
	lo, hi, ok := selection(ce)
	if !ok {
		ce.anchor = -1
		return false
	}

	remove_range(&ce.text, lo, hi)
	ce.cursor = lo
	ce.anchor = -1
	ce.changed = true
	index_lines(ce)

	return true
}

@(private)
insert :: proc(ce: ^Code_Editor, s: string) {
	delete_selection(ce)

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
copy_selection :: proc(ce: ^Code_Editor) -> bool {
	lo, hi, ok := selection(ce)
	if !ok {
		return false
	}

	clear(&ce.copied)
	append(&ce.copied, ..ce.text[lo:hi])

	return true
}

@(private)
clean_paste :: proc(s: string) -> string {
	out := make([dynamic]u8, 0, len(s), context.temp_allocator)

	for ch in transmute([]u8)s {
		if (ch >= ' ' && ch <= '~') || ch == '\n' || ch == '\t' {
			append(&out, ch)
		}
	}

	return string(out[:])
}

@(private)
code_update :: proc(ed: ^Editors, input: Input) -> Action {
	ce := &ed.code
	mem := ed.mem
	k := input.keys
	ctrl := .Ctrl in input.mods
	shift := .Shift in input.mods
	rows := code_rows(mem)
	action := Action.None

	if input.shortcut == 'f' {
		start_find(ed)
		return .None
	}

	if input.shortcut == '\t' {
		open_tab(ce, (ce.tab + (-1 if shift else 1)) %% len(ce.tabs))
		return .None
	}

	if find_update(ed, input) {
		return .None
	}

	switch input.shortcut {
	case 'z':
		if shift {
			restore(ce, &ce.redo, &ce.undo)
		} else {
			restore(ce, &ce.undo, &ce.redo)
		}
	case 'y':
		restore(ce, &ce.redo, &ce.undo)
	case 'a':
		ce.anchor = 0
		ce.cursor = len(ce.text)
	case 'c':
		if copy_selection(ce) {
			action = .Copy
		}
	}

	typing := input.typed != "" && k & EDIT_KEYS == {} && input.shortcut == 0
	edits := input.typed != "" || k & EDIT_KEYS != {} || input.shortcut == 'x' || input.shortcut == 'v'

	if edits && !(typing && ce.typing) {
		push_undo(ce)
	}
	if edits {
		ce.typing = typing
	}

	switch input.shortcut {
	case 'x':
		if copy_selection(ce) {
			delete_selection(ce)
			action = .Copy
		}
	case 'v':
		insert(ce, clean_paste(input.clipboard))
	}

	for ch in input.typed {
		if ch >= ' ' && ch <= '~' {
			buf := [1]u8{u8(ch)}
			insert(ce, string(buf[:]))
		}
	}

	if .Enter in k {
		delete_selection(ce)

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
		insert(ce, "\t")
	}

	if .Backspace in k && !delete_selection(ce) && ce.cursor > 0 {
		ce.cursor -= 1
		remove(ce, ce.cursor)
	}

	if .Delete in k && !delete_selection(ce) && ce.cursor < len(ce.text) {
		remove(ce, ce.cursor)
	}

	if k & MOVE_KEYS != {} {
		ce.typing = false
		if !shift {
			ce.anchor = -1
		} else if ce.anchor < 0 {
			ce.anchor = ce.cursor
		}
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
	} else if k != {} || input.typed != "" || edits {
		ce.want_x = x_of(mem, ce, ce.cursor)
	}

	if k != {} || input.typed != "" || input.shortcut != 0 {
		scroll_to_cursor(mem, ce)
	}

	m := ed.mouse
	_, h := rico.screen_size(mem)

	if .Left in m.buttons && m.y >= BAR_H && m.y < h - BAR_H {
		l := clamp(ce.top + (m.y - BAR_H - 1) / rico.LINE_HEIGHT, 0, len(ce.lines) - 1)
		ce.cursor = pos_at_x(mem, ce, l, m.x - MARGIN + ce.left)
		if clicked(ed, .Left) {
			ce.anchor = ce.cursor
		}
		ce.want_x = x_of(mem, ce, ce.cursor)
		ce.typing = false
		ed.blink = 0
	}

	if m.wheel != 0 {
		ce.top = clamp(ce.top - m.wheel * 3, 0, len(ce.lines) - 1)
	}

	return action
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
	lo, hi, selected := selection(ce)
	fennel := ed.rom.lang == .Fennel

	for i in 0..<rows {
		l := ce.top + i
		if l >= len(ce.lines) {
			break
		}

		y := BAR_H + 2 + i * rico.LINE_HEIGHT
		start, end := ce.lines[l], line_end(ce, l)

		if selected && lo <= end && hi > start {
			a := max(lo, start)
			b := min(hi, end)
			x0 := MARGIN - ce.left + x_of(mem, ce, a) - 1
			x1 := MARGIN - ce.left + x_of(mem, ce, b) - 1
			if hi > end {
				x1 += 3
			}
			rico.rectfill(mem, x0, y, x1, y + rico.LINE_HEIGHT - 1, SELECTION)
		}

		if fennel {
			draw_fennel_line(mem, string(ce.text[start:end]), MARGIN - ce.left, y)
		} else {
			draw_code_line(mem, string(ce.text[start:end]), MARGIN - ce.left, y)
		}
	}

	cl := line_of(ce, ce.cursor)
	if ed.blink / 20 % 2 == 0 && cl >= ce.top && cl < ce.top + rows {
		x := MARGIN - ce.left + x_of(mem, ce, ce.cursor)
		y := BAR_H + 2 + (cl - ce.top) * rico.LINE_HEIGHT

		ch: u8 = ' '
		if ce.cursor < len(ce.text) && ce.text[ce.cursor] != '\n' {
			ch = ce.text[ce.cursor]
		}

		draw_cursor(ed, mem, x - 1, y, char_w(mem, ch) + 1)
		if ch != ' ' && ch != '\t' {
			rico.glyph(mem, rune(ch), x, y, BG)
		}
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

	in_text := false
	braces := 0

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
		case ch == '`' || (ch == '}' && in_text && braces == 0):
			for j < len(s) && s[j] != '`' && s[j] != '{' {
				if s[j] == '\\' {
					j += 1
				}
				j += 1
			}
			in_text = j < len(s) && s[j] == '{'
			braces = 0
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
			word := s[i:j]
			k := j
			for k < len(s) && s[k] == ' ' {
				k += 1
			}
			switch {
			case word == "true" || word == "false" || word == "nil":
				col = NUMBER
			case slice.contains(KEYWORDS[:], word):
				col = KEYWORD
			case slice.contains(API_NAMES[:], word):
				col = API_CALL
			case k < len(s) && s[k] == '(':
				col = FUNC
			}
		case ch != ' ' && ch != '\t':
			col = PUNCT
			if ch == '{' {
				braces += 1
			}
			if ch == '}' {
				braces -= 1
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


@(private)
is_fennel_break :: proc(ch: u8) -> bool {
	switch ch {
	case ' ', '\t', '(', ')', '[', ']', '{', '}', '"', ';':
		return true
	}
	return false
}

@(private)
draw_fennel_line :: proc(mem: ^rico.Memory, s: string, x, y: int) {
	cx := x
	i := 0
	call := false
	def := false

	for i < len(s) {
		ch := s[i]
		j := i + 1
		col: u8 = CODE_TEXT

		switch {
		case ch == ';':
			j = len(s)
			col = COMMENT
		case ch == '"':
			for j < len(s) && s[j] != '"' {
				if s[j] == '\\' {
					j += 1
				}
				j += 1
			}
			j = min(j + 1, len(s))
			col = STRING
		case is_digit(ch):
			for j < len(s) && !is_fennel_break(s[j]) {
				j += 1
			}
			col = NUMBER
		case ch == ':':
			for j < len(s) && !is_fennel_break(s[j]) {
				j += 1
			}
			col = STRING
		case !is_fennel_break(ch):
			for j < len(s) && !is_fennel_break(s[j]) {
				j += 1
			}
			word := s[i:j]
			switch {
			case word == "true" || word == "false" || word == "nil":
				col = NUMBER
			case slice.contains(FENNEL_KEYWORDS[:], word):
				col = KEYWORD
			case slice.contains(API_NAMES[:], word):
				col = API_CALL
			case strings.contains_rune("+-*/%=<>.", rune(ch)):
				col = PUNCT
			case call || def:
				col = FUNC
			}
		case ch != ' ' && ch != '\t':
			col = PUNCT
		}

		if ch != ' ' && ch != '\t' {
			def = s[i:j] == "fn" || s[i:j] == "lambda"
			call = ch == '('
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

@(private)
start_find :: proc(ed: ^Editors) {
	ce := &ed.code

	ce.finding = true
	ce.typing = false
	ed.status_left = 0

	if lo, hi, ok := selection(ce); ok && !slice.contains(ce.text[lo:hi], '\n') {
		clear(&ce.query)
		append(&ce.query, ..ce.text[lo:hi])
	}
}

@(private)
find_update :: proc(ed: ^Editors, input: Input) -> bool {
	ce := &ed.code
	k := input.keys

	if !ce.finding {
		return false
	}

	if .Escape in k {
		ce.finding = false
		return true
	}

	if k & MOVE_KEYS != {} || clicked(ed, .Left) {
		ce.finding = false
		return false
	}

	used := input.typed != "" || k & EDIT_KEYS != {} || input.shortcut == 'v'
	if !used {
		return false
	}

	changed := false

	for ch in input.typed {
		if ch >= ' ' && ch <= '~' {
			append(&ce.query, u8(ch))
			changed = true
		}
	}

	if input.shortcut == 'v' {
		for ch in transmute([]u8)clean_paste(input.clipboard) {
			if ch >= ' ' && ch <= '~' {
				append(&ce.query, ch)
				changed = true
			}
		}
	}

	if .Backspace in k && len(ce.query) > 0 {
		pop(&ce.query)
		changed = true
	}

	lo, _, ok := selection(ce)
	start := lo if ok else ce.cursor

	if changed {
		find_next(ce, start)
	}

	if .Enter in k {
		find_next(ce, start + 1)
	}

	ce.want_x = x_of(ed.mem, ce, ce.cursor)
	scroll_to_cursor(ed.mem, ce)
	ed.blink = 0

	return true
}

@(private)
lower :: proc(ch: u8) -> u8 {
	if ch >= 'A' && ch <= 'Z' {
		return ch + 32
	}

	return ch
}

@(private)
match_at :: proc(text, query: []u8, pos: int) -> bool {
	if pos + len(query) > len(text) {
		return false
	}

	for ch, i in query {
		if lower(text[pos + i]) != lower(ch) {
			return false
		}
	}

	return true
}

@(private)
find_next :: proc(ce: ^Code_Editor, from: int) -> bool {
	if len(ce.query) == 0 {
		return false
	}

	start := from
	for step in 0..=len(ce.tabs) {
		i := (ce.tab + step) % len(ce.tabs)
		text := tab_text(ce, i)

		for pos in start..<len(text) {
			if match_at(text, ce.query[:], pos) {
				go_tab(ce, i)
				ce.anchor = pos
				ce.cursor = pos + len(ce.query)
				return true
			}
		}
		start = 0
	}

	return false
}

@(private)
find_count :: proc(ce: ^Code_Editor) -> (index, total: int) {
	if len(ce.query) == 0 {
		return
	}

	lo, _, ok := selection(ce)

	for i in 0..<len(ce.tabs) {
		text := tab_text(ce, i)
		for pos in 0..<len(text) {
			if match_at(text, ce.query[:], pos) {
				total += 1
				if ok && i == ce.tab && pos == lo {
					index = total
				}
			}
		}
	}

	return
}