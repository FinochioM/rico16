package editors

import "core:fmt"
import "core:strings"
import "core:slice"
import "rico16:platform"
import "rico16:rico"

BG :: 1
BAR :: 2
DIM :: 3
TEXT :: 4
BRIGHT :: 5
ACCENT :: 15

BAR_H :: 9
STATUS_FRAMES :: 120

Tab :: enum u8 {
	Code, Sprite, Map, Sfx, Music,
}

TAB_NAMES := [Tab]string {
	.Code = "code",
	.Sprite = "sprite",
	.Map = "map",
	.Sfx = "sfx",
	.Music = "music",
}

TAB_KEYS := [Tab]platform.Key {
	.Code = .F1,
	.Sprite = .F2,
	.Map = .F3,
	.Sfx = .F4,
	.Music = .F5,
}

TABS_OFF :: bit_set[Tab]{.Music}

Action :: enum u8 {
	None, Save, Run, Copy,
}

Input :: struct {
	keys: platform.Keys,
	typed: string,
	mods: platform.Mods,
	shortcut: u8,
	mouse: platform.Mouse,
    clipboard: string,
}

Editors :: struct {
	mem: ^rico.Memory,
	rom: ^rico.Memory,
	tab: Tab,
	code: Code_Editor,
	tokens: int,
	status: string,
	status_col: u8,
	status_left: int,
	mouse: platform.Mouse,
	prev_buttons: platform.Mouse_Buttons,
	prev_x, prev_y: int,
	blink: int,

	sprite: int,
	size: int,
	grid: bool,
	sheet_from: int,
	sheet_drag: bool,
	sheet_scroll: int,
	page: int,
	color: u8,
	tool: Tool,
	layer: int,
	map_x, map_y: int,

	sfx: int,
	sfx_row: Sfx_Row,
	sfx_clip: rico.Sfx,
	sfx_copied: bool,
	playing: bool,
	sfx_undo: Art_Undo,

	skin: [Part]rico.Image,
	skin_loaded: int,

	pointer: Pointer,

	sprite_undo: Art_Undo,
	map_undo: Art_Undo,
	echo_page: bool,

	brush: int,
	mirror_x, mirror_y: bool,
	stroke: bool,
	line_from: [2]int,
	line_set: bool,
	mods: platform.Mods,

	sel: Rect,
	sel_on: bool,
	sel_making, sel_moving: bool,
	sel_from, sel_grab: [2]int,
	sel_sprite, sel_size: int,
	lifted: bool,
	lift, under: [BLOCK_PIXELS * BLOCK_PIXELS]u8,
	clip: [BLOCK_PIXELS * BLOCK_PIXELS]u8,
	clip_w, clip_h: int,
	clip_block: bool,
	clip_pal: [MAX_BLOCK * MAX_BLOCK]u8,

	preview_on, preview_drag: bool,
	preview_at, preview_grab: [2]int,
	flags_open: bool,
	ui_hold: bool,
	slider: int,
	slider_on: bool,

	content: []bool,

	map_tool: Tool,
	map_zoom: int,
	map_grid, map_solo: bool,

	tile_flip_x, tile_flip_y: bool,
	tile_pal: int,
}

init :: proc(ed: ^Editors, rom: ^rico.Memory) {
	ed.mem = new(rico.Memory)
	rico.init(ed.mem, .Standard)
	ed.rom = rom
	ed.content = make([]bool, rico.SCREEN_MAX_W * rico.SCREEN_MAX_H)
    ed.color = 5
	ed.size = 1
	ed.brush = 1
	ed.preview_on = true
	ed.preview_at = {CANVAS.x + CANVAS.w, CANVAS.y}
	ed.map_grid = true

	set_code(ed, "")
}

destroy :: proc(ed: ^Editors) {
	code_destroy(&ed.code)
	art_destroy(&ed.sprite_undo)
	art_destroy(&ed.map_undo)
	art_destroy(&ed.sfx_undo)
	skin_destroy(ed)
	delete(ed.status)
	delete(ed.content)
	free(ed.mem)
}

set_status :: proc(ed: ^Editors, text: string, col: u8 = TEXT) {
	delete(ed.status)
	ed.status = strings.clone(text)
	ed.status_col = col
	ed.status_left = STATUS_FRAMES
}

update :: proc(ed: ^Editors, input: Input) -> Action {
	ed.mouse = input.mouse
	ed.mods = input.mods

	defer {
		ed.prev_buttons = input.mouse.buttons
		ed.prev_x, ed.prev_y = input.mouse.x, input.mouse.y
	}

	if ed.status_left > 0 {
		ed.status_left -= 1
	}

	sfx_watch(ed)

	switch input.shortcut {
	case 's':
		return .Save
	case 'r':
		return .Run
	case '1'..='5':
		if t := Tab(input.shortcut - '1'); t not_in TABS_OFF {
			ed.tab = t
		}
		return .None
	}

	if tab_key(ed, input.keys) {
		return .None
	}

	if clicked(ed, .Left) && ed.mouse.y < BAR_H {
		for t in Tab {
			if t in TABS_OFF {
				continue
			}
			x0, x1 := tab_span(ed, t)
			if ed.mouse.x >= x0 && ed.mouse.x <= x1 {
				ed.tab = t
			}
		}

		if ed.tab == .Code {
			code_tabs_click(ed)
		}

		return .None
	}

	switch ed.tab {
	case .Code:
        return code_update(ed, input)
	case .Sprite:
		sprite_update(ed, input)
	case .Map:
		map_update(ed, input)
	case .Sfx:
		sfx_update(ed, input)
	case .Music:
	}

	return .None
}

draw :: proc(ed: ^Editors) {
	mem := ed.mem
	w, h := rico.screen_size(mem)

	mem.palettes = ed.rom.palettes
	ed.pointer = .Arrow
	slice.zero(ed.content)

	rico.cls(mem, BG)

	if layout := LAYOUTS[ed.tab]; has(ed, layout) {
		rico.draw_image(mem, ed.skin[layout], 0, 0)
	}

	switch ed.tab {
	case .Code:
		code_draw(ed)
	case .Sprite:
		sprite_draw(ed)
	case .Map:
		map_draw(ed)
	case .Sfx:
		sfx_draw(ed)
	case .Music:
	}

	if ed.tab == .Code && ed.mouse.y >= BAR_H && ed.mouse.y < h - BAR_H {
		ed.pointer = .Beam
	}

	if has(ed, .Topbar) {
		rico.draw_image(mem, ed.skin[.Topbar], 0, 0)
	} else {
		rico.rectfill(mem, 0, 0, w - 1, BAR_H - 1, BAR)
	}

	for t in Tab {
		if t in TABS_OFF {
			continue
		}
		x0, x1 := tab_span(ed, t)
		r := Rect{x0, 0, x1 - x0 + 1, BAR_H}

		if inside(ed, r) {
			ed.pointer = .Hand
		}

		if cell(ed, .Tabs, int(t), 1 if t == ed.tab else 0, r) {
			continue
		}

		col: u8 = DIM
		if t == ed.tab {
			rico.rectfill(mem, x0 - 2, 0, x1 + 2, BAR_H - 1, BG)
			col = BRIGHT
		}
		rico.print(mem, TAB_NAMES[t], x0, 1, col)
	}

	if ed.tab == .Code {
		code_tabs_draw(ed)
	}

	if has(ed, .Statusbar) {
		rico.draw_image(mem, ed.skin[.Statusbar], 0, h - BAR_H)
	} else {
		rico.rectfill(mem, 0, h - BAR_H, w - 1, h - 1, BAR)
	}

	if ed.status_left > 0 {
		rico.print(mem, ed.status, 2, h - BAR_H + 1, ed.status_col)
	} else {
		rico.print(mem, status_text(ed), 2, h - BAR_H + 1, TEXT)
	}
}

@(private)
status_text :: proc(ed: ^Editors) -> string {
	switch ed.tab {
	case .Code:
		if ed.code.finding {
			i, n := find_count(&ed.code)
			return fmt.tprintf("find: %s   %d/%d", string(ed.code.query[:]), i, n)
		}
		l := line_of(&ed.code, ed.code.cursor)
		return fmt.tprintf("line %d/%d   %d tokens", l + 1, len(ed.code.lines), ed.tokens)
	case .Sprite:
		return sprite_status(ed)
	case .Map:
		return map_status(ed)
	case .Sfx:
		return sfx_status(ed)
	case .Music:
	}

	return ""
}

stop_sound :: proc(ed: ^Editors) {
	rico.sound_stop(ed.mem)
	ed.playing = false
}

@(private)
tab_span :: proc(ed: ^Editors, tab: Tab) -> (x0, x1: int) {
	if has(ed, .Tabs) {
		tw := cell_size(ed, .Tabs).x
		x0 = 4 + int(tab) * tw
		return x0, x0 + tw - 1
	}

	x := 4
	for t in Tab {
		tw := rico.text_width(ed.mem, TAB_NAMES[t])
		if t == tab {
			return x, x + tw - 1
		}
		x += tw + 8
	}

	return
}

@(private)
clicked :: proc(ed: ^Editors, b: platform.Mouse_Button) -> bool {
	return b in ed.mouse.buttons && b not_in ed.prev_buttons
}

tab_key :: proc(ed: ^Editors, keys: platform.Keys) -> bool {
	for t in Tab {
		if t not_in TABS_OFF && TAB_KEYS[t] in keys {
			ed.tab = t
			return true
		}
	}

	return false
}

to_rgb :: proc(ed: ^Editors, out: []u32) {
	mem := ed.mem
	w, h := rico.screen_size(mem)
	ui := rico.RICO_PALETTE

	for i in 0..<w * h {
		c := mem.screen[i]
		if ed.content[i] {
			out[i] = mem.palettes[c >> 4][c & 15]
		} else {
			out[i] = ui[c & 15]
		}
	}
}

wants_escape :: proc(ed: ^Editors) -> bool {
	return ed.tab == .Code && ed.code.finding
}