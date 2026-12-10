package main

import "core:strings"
import "rico16:platform"
import "rico16:rico"
import "rico16:player"
import "rico16:editors"

TEXT :: 4
BRIGHT :: 5
GOOD :: 9
BAD :: 12
PROMPT :: 15
KEY :: GOOD
MAX_LINES :: 100

Line :: struct {
	text: string,
	col: u8,
	x: int,
	key: string,
	key_x: int,
}

Shell :: struct {
	mem: ^rico.Memory,
	lines: [dynamic]Line,
	input: [dynamic]u8,
	history: [dynamic]string,
	hist_pos: int,
	blink: int,
	banner: int,
}

shell_init :: proc(sh: ^Shell) {
	sh.mem = new(rico.Memory)
	rico.init(sh.mem, .Standard)

	shell_banner(sh)
}

shell_banner :: proc(sh: ^Shell) {
	sh.banner = len(sh.lines)

	for _ in BOOT_LINES {
		shell_print(sh, "")
	}
}

shell_destroy :: proc(sh: ^Shell) {
	shell_clear(sh)
	delete(sh.lines)

	for h in sh.history {
		delete(h)
	}

	delete(sh.history)
	delete(sh.input)

	free(sh.mem)
}

shell_print :: proc(sh: ^Shell, text: string, col: u8 = TEXT, x := 0) {
	w, _ := rico.screen_size(sh.mem)

	if text == "" {
		append(&sh.lines, Line{col = col})
	}

	for l in player.wrap(sh.mem, text, w - 4 - x) {
		append(&sh.lines, Line{text = strings.clone(l), col = col, x = x})
	}

	for len(sh.lines) > MAX_LINES {
		delete(sh.lines[0].text)
		ordered_remove(&sh.lines, 0)
		sh.banner = max(sh.banner - 1, -1)
	}
}

shell_clear :: proc(sh: ^Shell) {
	for l in sh.lines {
		delete(l.text)
	}

	clear(&sh.lines)
	sh.banner = -1
}

shell_input :: proc(sh: ^Shell, typed: string, keys: platform.Keys) -> (line: string, ok: bool) {
	for ch in typed {
		if ch >= ' ' && ch <= '~' {
			append(&sh.input, u8(ch))
		}
	}

	if .Backspace in keys && len(sh.input) > 0 {
		pop(&sh.input)
	}

	if .Up in keys && sh.hist_pos > 0 {
		sh.hist_pos -= 1
		set_input(sh, sh.history[sh.hist_pos])
	}

	if .Down in keys && sh.hist_pos < len(sh.history) {
		sh.hist_pos += 1
		set_input(sh, sh.history[sh.hist_pos] if sh.hist_pos < len(sh.history) else "")
	}

	if .Enter not_in keys {
		return
	}

	line = strings.clone(string(sh.input[:]), context.temp_allocator)
	clear(&sh.input)

	shell_print(sh, strings.concatenate({"> ", line}, context.temp_allocator), PROMPT)

	if line != "" {
		append(&sh.history, strings.clone(line))
	}

	sh.hist_pos = len(sh.history)

	return line, true
}

set_input :: proc(sh: ^Shell, s:string) {
	clear(&sh.input)
	append(&sh.input, s)
}

shell_draw :: proc(sh: ^Shell, ed: ^editors.Editors) {
	mem := sh.mem
	_, h := rico.screen_size(mem)

	rico.cls(mem, 0)

	rows := (h - 4) / rico.LINE_HEIGHT - 1
	start := max(len(sh.lines) - rows, 0)
	y := 2

	if sh.banner >= 0 {
		boot_banner(mem, y + (sh.banner - start) * rico.LINE_HEIGHT, BANNER_DONE)
	}
	
	for l in sh.lines[start:] {
		if l.key != "" {
			rico.print(mem, l.key, 2 + l.key_x, y, KEY)
		}
		rico.print(mem, l.text, 2 + l.x, y, l.col)
		y += rico.LINE_HEIGHT
	}

	x := rico.print(mem, ">", 2, y, PROMPT) + 2
	x = rico.print(mem, string(sh.input[:]), x, y, BRIGHT)

	if sh.blink / 20 % 2 == 0 {
		editors.draw_cursor(ed, mem, x - 1, y, rico.SPACE_WIDTH + 2)
	}
}