package editors

import "core:fmt"
import "rico16:rico"

BRUSH_DOWN :: Rect{4, 10, 11, 9}
BRUSH_UP :: Rect{51, 10, 11, 9}
MUSIC_PLAY :: Rect{224, 10, 29, 9}

ROWS_Y :: 20
ROW_H :: 10
MUSIC_ROWS :: 19

FLAG_LABELS := [rico.Pattern_Flag]string{.Loop_Start = "[", .Loop_End = "]", .Stop = "x"}

cell_rect :: proc(row, ch: int) -> Rect {
	return {24 + ch * 30, ROWS_Y + row * ROW_H, 29, 9}
}

flag_rect :: proc(row: int, f: rico.Pattern_Flag) -> Rect {
	return {150 + int(f) * 14, ROWS_Y + row * ROW_H, 13, 9}
}

@(private)
music_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse

	if pressed_on(ed, BRUSH_DOWN) {ed.brush = max(ed.brush - 1, 0)}
	if pressed_on(ed, BRUSH_UP) {ed.brush = min(ed.brush + 1, rico.MAX_SFX - 1)}

	scroll := -m.wheel * 3
	if .Up in k {scroll -= 1}
	if .Down in k {scroll += 1}
	if .Page_Up in k {scroll -= MUSIC_ROWS}
	if .Page_Down in k {scroll += MUSIC_ROWS}
	ed.music_top = clamp(ed.music_top + scroll, 0, rico.MAX_PATTERNS - MUSIC_ROWS)

	for row in 0..<MUSIC_ROWS {
		p := ed.music_top + row
		pat := &ed.rom.patterns[p]

		for ch in 0..<rico.MUSIC_CHANNELS {
			if !inside(ed, cell_rect(row, ch)) {
				continue
			}

			if clicked(ed, .Left) {
				pat.sfx[ch] = i8(ed.brush)
				ed.pattern = p
			} else if clicked(ed, .Right) {
				pat.sfx[ch] = -1
				ed.pattern = p
			}
		}

		for f in rico.Pattern_Flag {
			if pressed_on(ed, flag_rect(row, f)) {
				pat.flags ~= {f}
			}
		}

		if pressed_on(ed, {0, ROWS_Y + row * ROW_H, 22, 9}) {
			ed.pattern = p
		}
	}

	if pressed_on(ed, MUSIC_PLAY) || input.typed == " " {
		if ed.mem.music.pattern >= 0 {
			stop_sound(ed)
		} else {
			rico.music(ed.mem, ed.pattern)
		}
	}
}

@(private)
music_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	playing := ed.mem.music.pattern

	stepper(ed, BRUSH_DOWN, BRUSH_UP, fmt.tprintf("sfx %d", ed.brush))
	button(ed, MUSIC_PLAY, "stop" if playing >= 0 else "play", playing >= 0, .Icons, int(Icon.Stop if playing >= 0 else Icon.Play))

	for row in 0..<MUSIC_ROWS {
		p := ed.music_top + row
		pat := &ed.rom.patterns[p]
		y := ROWS_Y + row * ROW_H

		if p == playing {
			rico.rectfill(mem, 0, y - 1, 255, y + 8, BAR)
		}

		col: u8 = BRIGHT if p == ed.pattern else DIM
		rico.print(mem, fmt.tprintf("%02d", p), 4, y + 1, col)

		for ch in 0..<rico.MUSIC_CHANNELS {
			n := int(pat.sfx[ch])
			label := "--" if n < 0 else fmt.tprintf("%02d", n)
			button(ed, cell_rect(row, ch), label, n >= 0 && n == ed.brush)

			if inside(ed, cell_rect(row, ch)) {
				frame(mem, cell_rect(row, ch), ACCENT)
			}
		}

		for f in rico.Pattern_Flag {
			button(ed, flag_rect(row, f), FLAG_LABELS[f], f in pat.flags, .Icons, int(Icon.Loop_Start) + int(f))
		}
	}
}