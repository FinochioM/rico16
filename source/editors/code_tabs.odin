package editors

import "core:fmt"
import "core:strings"
import "rico16:rico"
import "rico16:script"

MAX_CODE_TABS :: 16
CODE_TAB_W :: 8

Code_Tab :: struct {
	text: [dynamic]u8,
	undo: [dynamic]Snapshot,
	redo: [dynamic]Snapshot,
	cursor, top, left: int,
}

@(private)
tab_destroy :: proc(t: ^Code_Tab) {
	clear_snapshots(&t.undo)
	clear_snapshots(&t.redo)
	delete(t.undo)
	delete(t.redo)
	delete(t.text)
	t^ = {}
}

@(private)
tabs_clear :: proc(ce: ^Code_Editor) {
	if len(ce.tabs) > 0 {
		put_away(ce)
	}
	for &t in ce.tabs {
		tab_destroy(&t)
	}
	clear(&ce.tabs)
}

@(private)
put_away :: proc(ce: ^Code_Editor) {
	ce.tabs[ce.tab] = {ce.text, ce.undo, ce.redo, ce.cursor, ce.top, ce.left}
	ce.text, ce.undo, ce.redo = {}, {}, {}
}

@(private)
take_out :: proc(ce: ^Code_Editor, i: int) {
	t := ce.tabs[i]
	ce.tabs[i] = {}

	ce.text, ce.undo, ce.redo = t.text, t.undo, t.redo
	ce.cursor, ce.top, ce.left = t.cursor, t.top, t.left
	ce.tab = i
	ce.anchor = -1
	ce.typing = false
	index_lines(ce)
}

@(private)
go_tab :: proc(ce: ^Code_Editor, i: int) {
	if i != ce.tab {
		put_away(ce)
		take_out(ce, i)
	}
}

@(private)
open_tab :: proc(ce: ^Code_Editor, i: int) {
	from := ce.tab
	if i == from {
		return
	}

	go_tab(ce, i)
	if len(ce.tabs[from].text) == 0 {
		tab_destroy(&ce.tabs[from])
		ordered_remove(&ce.tabs, from)
		if from < ce.tab {
			ce.tab -= 1
		}
		ce.changed = true
	}
}

@(private)
new_tab :: proc(ce: ^Code_Editor) {
	if len(ce.tabs) < MAX_CODE_TABS && len(ce.text) > 0 {
		append(&ce.tabs, Code_Tab{})
		go_tab(ce, len(ce.tabs) - 1)
	}
}

full_code :: proc(ed: ^Editors, allocator := context.allocator) -> string {
	ce := &ed.code
	sb := strings.builder_make(allocator)
	mark := script.TAB_MARK_FENNEL if ed.rom.lang == .Fennel else script.TAB_MARK

	last := 0
	for i in 0..<len(ce.tabs) {
		if len(tab_text(ce, i)) > 0 {
			last = i
		}
	}

	for i in 0..=last {
		if i > 0 {
			fmt.sbprintf(&sb, "\n%s\n", mark)
		}
		strings.write_bytes(&sb, tab_text(ce, i))
	}
	return strings.to_string(sb)
}

@(private)
tab_text :: proc(ce: ^Code_Editor, i: int) -> []u8 {
	return ce.text[:] if i == ce.tab else ce.tabs[i].text[:]
}

@(private)
split_tabs :: proc(ce: ^Code_Editor, code: string) {
	append(&ce.tabs, Code_Tab{})
	start := 0

	for at := 0; at < len(code); {
		size := strings.index_byte(code[at:], '\n')
		end := at + size if size >= 0 else len(code)

		if script.is_tab_mark(code[at:end]) && len(ce.tabs) < MAX_CODE_TABS {
			append(&ce.tabs[len(ce.tabs) - 1].text, code[start:max(at - 1, start)])
			append(&ce.tabs, Code_Tab{})
			start = min(end + 1, len(code))
		}
		at = end + 1
	}
	append(&ce.tabs[len(ce.tabs) - 1].text, code[start:])
}

@(private)
code_tab_rect :: proc(ed: ^Editors, i: int) -> Rect {
	w, _ := rico.screen_size(ed.mem)
	cells := min(len(ed.code.tabs) + 1, MAX_CODE_TABS)
	return {w - (cells - i) * CODE_TAB_W, 0, CODE_TAB_W, BAR_H}
}

@(private)
code_tabs_click :: proc(ed: ^Editors) {
	ce := &ed.code
	for i in 0..<len(ce.tabs) {
		if inside(ed, code_tab_rect(ed, i)) {
			open_tab(ce, i)
			return
		}
	}

	if len(ce.tabs) < MAX_CODE_TABS && inside(ed, code_tab_rect(ed, len(ce.tabs))) {
		new_tab(ce)
	}
}

@(private)
code_tabs_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	for i in 0..<min(len(ed.code.tabs) + 1, MAX_CODE_TABS) {
		r := code_tab_rect(ed, i)
		if inside(ed, r) {
			ed.pointer = .Hand
		}

		label := fmt.tprintf("%d", i + 1) if i < len(ed.code.tabs) else "+"
		col := u8(INK)
		if i == ed.code.tab {
			rico.rectfill(mem, r.x, r.y, r.x + r.w - 1, r.y + r.h - 1, BG)
			col = BRIGHT
		}
		rico.print(mem, label, r.x + (r.w - rico.text_width(mem, label) + 1) / 2, 1, col)
	}
}