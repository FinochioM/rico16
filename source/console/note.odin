package main

import "core:fmt"
import "core:strings"
import "rico16:rico"

NOTE_FRAMES :: 150

Note :: struct {
	text: string,
	col: u8,
	left: int,
}

note :: proc(con: ^Console, text: string, col: u8 = GOOD) {
	delete(con.note.text)
	con.note = {strings.clone(text), col, NOTE_FRAMES}
}

note_draw :: proc(con: ^Console, w, h: int) {
	text, col := con.note.text, con.note.col
	if con.note.left == 0 {
		if !con.recording {
			return
		}
		text = fmt.tprintf("gif %d/%d s, F8 stops", con.gif.frames / 30, GIF_FRAMES / 30)
		col = PROMPT
	}

	font := &con.shell.mem.font
	pal := rico.RICO_PALETTE
	box_w := min(rico.text_width(con.shell.mem, text) + 6, w)
	top := h - rico.LINE_HEIGHT - 4

	for y in top..<h {
		for x in 0..<box_w {
			con.pixels[y * w + x] = pal[0]
		}
	}

	x := 3
	for r in text {
		c := r if r < 128 && font[min(r, 127)].width > 0 else '?'
		g := font[c]

		for bits, row in g.rows {
			for column in 0..<g.width {
				if bits & (1 << uint(column)) != 0 && x + column < w {
					con.pixels[(top + 2 + row) * w + x + column] = pal[col]
				}
			}
		}
		x += g.width + 1
	}
}