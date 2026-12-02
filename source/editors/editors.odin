package editors

import "core:fmt"
import "core:strings"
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
	page: int,
	color: u8,
	tool: Tool,
	layer: int,
	map_x, map_y: int,

	sfx: int,
	wave: rico.Wave,
	fx: rico.Effect,
	brush: int,
	pattern: int,
	music_top: int,
}

init :: proc(ed: ^Editors, rom: ^rico.Memory) {
	ed.mem = new(rico.Memory)
	rico.init(ed.mem, .Standard)
	ed.rom = rom
    ed.color = 5

	set_code(ed, "")
}

destroy :: proc(ed: ^Editors) {
	code_destroy(&ed.code)
	delete(ed.status)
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
	defer {
		ed.prev_buttons = input.mouse.buttons
		ed.prev_x, ed.prev_y = input.mouse.x, input.mouse.y
	}

	if ed.status_left > 0 {
		ed.status_left -= 1
	}

	ed.mem.sfx = ed.rom.sfx
	ed.mem.patterns = ed.rom.patterns

	switch input.shortcut {
	case 's':
		return .Save
	case 'r':
		return .Run
	case '1'..='5':
		ed.tab = Tab(input.shortcut - '1')
		return .None
	}

	if clicked(ed, .Left) && ed.mouse.y < BAR_H {
		for t in Tab {
			x0, x1 := tab_span(ed.mem, t)
			if ed.mouse.x >= x0 && ed.mouse.x <= x1 {
				ed.tab = t
			}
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
		music_update(ed, input)
	}

	return .None
}

draw :: proc(ed: ^Editors) {
	mem := ed.mem
	w, h := rico.screen_size(mem)

	mem.palettes = ed.rom.palettes

	rico.cls(mem, BG)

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
		music_draw(ed)
	}

	rico.rectfill(mem, 0, 0, w - 1, BAR_H - 1, BAR)
	for t in Tab {
		x0, x1 := tab_span(mem, t)
		col: u8 = DIM
		if t == ed.tab {
			rico.rectfill(mem, x0 - 2, 0, x1 + 2, BAR_H - 1, BG)
			col = BRIGHT
		}
		rico.print(mem, TAB_NAMES[t], x0, 1, col)
	}

	rico.rectfill(mem, 0, h - BAR_H, w - 1, h - 1, BAR)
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
		l := line_of(&ed.code, ed.code.cursor)
		return fmt.tprintf("line %d/%d   %d tokens", l + 1, len(ed.code.lines), ed.tokens)
	case .Sprite:
		return fmt.tprintf("sprite %d   colour %d   rmb picks a colour", ed.sprite, ed.color)
	case .Map:
		if cx, cy, ok := map_cell(ed); ok {
			return fmt.tprintf("x %d y %d   tile %d   layer %d", cx, cy, ed.sprite, ed.layer)
		}
		return fmt.tprintf("tile %d   layer %d   rmb picks, mmb or arrows pan", ed.sprite, ed.layer)
	case .Sfx:
		if inside(ed, PITCH_AREA) || inside(ed, VOL_AREA) {
			n := ed.rom.sfx[ed.sfx].notes[note_at(ed)]
			return fmt.tprintf("note %d   pitch %d   vol %d   %s %s", note_at(ed), n.pitch, n.vol, WAVE_NAMES[n.wave], FX_NAMES[n.fx])
		}
		return "lmb draws, rmb silences   space plays"
	case .Music:
		return fmt.tprintf("pattern %d   lmb puts sfx %d, rmb clears   space plays", ed.pattern, ed.brush)
	}

	return "ctrl+s save   ctrl+r run   esc shell"
}

stop_sound :: proc(ed: ^Editors) {
	rico.sound_stop(ed.mem)
}

@(private)
tab_span :: proc(mem: ^rico.Memory, tab: Tab) -> (x0, x1: int) {
	x := 4
	for t in Tab {
		tw := rico.text_width(mem, TAB_NAMES[t])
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