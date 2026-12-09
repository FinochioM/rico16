package main

import "core:strings"
import "rico16:platform"
import "rico16:rico"
import "rico16:player"
import "rico16:editors"
import "rico16:luabind"
import "rico16:cart"
import "core:fmt"

TEXT :: 4
BRIGHT :: 5
GOOD :: 9
BAD :: 12
PROMPT :: 15
KEY :: GOOD
MAX_LINES :: 100
BANNER_SCALE :: 2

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
	logo: rico.Image,
	banner: int,
}

shell_init :: proc(sh: ^Shell) {
	sh.mem = new(rico.Memory)
	rico.init(sh.mem, .Standard)

	sh.logo, _ = rico.load_image(sh.mem, boot_file("logo.png"))
	shell_banner(sh)
}

shell_banner :: proc(sh: ^Shell) {
	sh.banner = len(sh.lines)

	x, rows := 0, 0
	if sh.logo.w > 0 {
		x = sh.logo.w * BANNER_SCALE + 6
		rows = (sh.logo.h * BANNER_SCALE + rico.LINE_HEIGHT - 1) / rico.LINE_HEIGHT
	}

	info := [?][2]string {
		{"screen", "256x224 320x180 512x448"},
		{"palettes", "16 x 16 colours"},
		{"sprites", fmt.tprintf("%d of %dx%d", rico.MAX_SPRITES, rico.SPRITE_SIZE, rico.SPRITE_SIZE)},
		{"maps", fmt.tprintf("%d layers, mode 7", rico.MAP_LAYERS)},
		{"sound", fmt.tprintf("%d voices, %d KB", rico.VOICES, rico.SOUND_RAM / 1024)},
		{"lua", "5.4"},
		{"tokens", fmt.tprintf("%d", luabind.MAX_TOKENS)},
		{"cart", fmt.tprintf("%d KB", (cart.CAPACITY + rico.SOUND_RAM) / 1024)},
	}

	tab := 0
	for kv in info {
		tab = max(tab, rico.text_width(sh.mem, kv[0]))
	}
	tab += 6

	shell_print(sh, TITLE, BRIGHT, x)

	for kv in info {
		shell_print(sh, kv[1], TEXT, x + tab)
		l := &sh.lines[len(sh.lines) - 1]
		l.key = kv[0]
		l.key_x = x
	}

	for len(sh.lines) - sh.banner <= rows {
		shell_print(sh, "")
	}
}

shell_destroy :: proc(sh: ^Shell) {
	shell_clear(sh)
	delete(sh.lines)
	rico.image_delete(sh.logo)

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

	if sh.banner >= 0 && sh.logo.w > 0 {
		rico.draw_image_scaled(mem, sh.logo, 2, y + (sh.banner - start) * rico.LINE_HEIGHT, BANNER_SCALE)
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