package editors

import "rico16:rico"

@(private)
canvas_get :: proc(ed: ^Editors, x, y: int) -> u8 {
	n, i := block_pixel(ed, x, y)
	return ed.rom.sprites[n][i]
}

@(private)
canvas_put :: proc(ed: ^Editors, u: ^Art_Undo, x, y: int, c: u8) {
	n, i := block_pixel(ed, x, y)
	art_set(ed, u, .Pixel, n, i, int(c))
}

@(private)
canvas_clamped :: proc(ed: ^Editors) -> (x, y: int) {
	side := rico.SPRITE_SIZE * ed.size
	zoom := ZOOM / ed.size
	x = clamp((ed.mouse.x - CANVAS.x) / zoom, 0, side - 1)
	y = clamp((ed.mouse.y - CANVAS.y) / zoom, 0, side - 1)
	return
}

@(private)
sel_start :: proc(ed: ^Editors, r: Rect) {
	ed.sel = r
	ed.sel_on = true
	ed.lifted = false
	ed.sel_sprite = ed.sprite
	ed.sel_size = ed.size
	ed.tool = .Select
}

@(private)
sel_drop :: proc(ed: ^Editors) {
	ed.sel_on = false
	ed.lifted = false
	ed.sel_making = false
	ed.sel_moving = false
}

@(private)
sel_check :: proc(ed: ^Editors) {
	if ed.tool != .Select || ed.sprite != ed.sel_sprite || ed.size != ed.sel_size {
		sel_drop(ed)
	}
}

@(private)
sel_mouse :: proc(ed: ^Editors, u: ^Art_Undo) {
	s := ed.sel

	if .Left not_in ed.mouse.buttons {
		if ed.sel_making && s.w == 1 && s.h == 1 {
			sel_drop(ed)
		}
		ed.sel_making = false
		ed.sel_moving = false
		return
	}

	x, y := canvas_clamped(ed)

	if clicked(ed, .Left) && inside(ed, CANVAS) {
		if ed.sel_on && x >= s.x && y >= s.y && x < s.x + s.w && y < s.y + s.h {
			ed.sel_moving = true
			ed.sel_grab = {x - s.x, y - s.y}
		} else {
			sel_drop(ed)
			ed.sel_making = true
			ed.sel_from = {x, y}
		}
	}

	if ed.sel_making {
		f := ed.sel_from
		sel_start(ed, {min(x, f.x), min(y, f.y), abs(x - f.x) + 1, abs(y - f.y) + 1})
	}

	if ed.sel_moving {
		nx, ny := x - ed.sel_grab.x, y - ed.sel_grab.y
		if nx != s.x || ny != s.y {
			sel_move(ed, u, nx, ny)
		}
	}
}

@(private)
sel_lift :: proc(ed: ^Editors) {
	s := ed.sel
	for j in 0..<s.h {
		for i in 0..<s.w {
			ed.lift[j * s.w + i] = canvas_get(ed, s.x + i, s.y + j)
			ed.under[j * s.w + i] = 0
		}
	}

	ed.lifted = true
}

@(private)
sel_place :: proc(ed: ^Editors, u: ^Art_Undo) {
	s := ed.sel
	for j in 0..<s.h {
		for i in 0..<s.w {
			ed.under[j * s.w + i] = canvas_get(ed, s.x + i, s.y + j)
			if c := ed.lift[j * s.w + i]; c != 0 {
				canvas_put(ed, u, s.x + i, s.y + j, c)
			}
		}
	}
}

@(private)
sel_move :: proc(ed: ^Editors, u: ^Art_Undo, x, y: int) {
	side := rico.SPRITE_SIZE * ed.size
	if !ed.lifted {
		sel_lift(ed)
	}

	s := ed.sel
	for j in 0..<s.h {
		for i in 0..<s.w {
			canvas_put(ed, u, s.x + i, s.y + j, ed.under[j * s.w + i])
		}
	}

	ed.sel.x = clamp(x, 0, side - s.w)
	ed.sel.y = clamp(y, 0, side - s.h)
	sel_place(ed, u)
}

@(private)
sel_copy :: proc(ed: ^Editors) {
	S :: rico.SPRITE_SIZE
	s := ed.sel

	if ed.sel_on {
		for j in 0..<s.h {
			for i in 0..<s.w {
				if ed.lifted {
					ed.clip[j * s.w + i] = ed.lift[j * s.w + i]
				} else {
					ed.clip[j * s.w + i] = canvas_get(ed, s.x + i, s.y + j)
				}
			}
		}
		ed.clip_w, ed.clip_h = s.w, s.h
		ed.clip_block = false
		return
	}

	side := S * ed.size
	for y in 0..<side {
		for x in 0..<side {
			ed.clip[y * side + x] = canvas_get(ed, x, y)
		}
	}
	for j in 0..<ed.size {
		for i in 0..<ed.size {
			ed.clip_pal[j * MAX_BLOCK + i] = ed.rom.sprite_pal[ed.sprite + j * rico.SHEET_COLS + i]
		}
	}
	ed.clip_w, ed.clip_h = side, side
	ed.clip_block = true
}

@(private)
sel_delete :: proc(ed: ^Editors, u: ^Art_Undo) {
	s := ed.sel

	if ed.sel_on {
		for j in 0..<s.h {
			for i in 0..<s.w {
				c: u8 = 0
				if ed.lifted {
					c = ed.under[j * s.w + i]
				}
				canvas_put(ed, u, s.x + i, s.y + j, c)
			}
		}
		sel_drop(ed)
		return
	}

	side := rico.SPRITE_SIZE * ed.size
	for y in 0..<side {
		for x in 0..<side {
			canvas_put(ed, u, x, y, 0)
		}
	}
}

@(private)
sel_paste :: proc(ed: ^Editors, u: ^Art_Undo) {
	S :: rico.SPRITE_SIZE
	side := S * ed.size
	if ed.clip_w == 0 {
		return
	}

	w := min(ed.clip_w, side)
	h := min(ed.clip_h, side)

	if ed.clip_block {
		sel_drop(ed)
		for y in 0..<h {
			for x in 0..<w {
				canvas_put(ed, u, x, y, ed.clip[y * ed.clip_w + x])
			}
		}
		for j in 0..<h / S {
			for i in 0..<w / S {
				art_set(ed, u, .Pal, ed.sprite + j * rico.SHEET_COLS + i, 0, int(ed.clip_pal[j * MAX_BLOCK + i]))
			}
		}
		return
	}

	x, y := 0, 0
	if ed.sel_on {
		x, y = ed.sel.x, ed.sel.y
	}
	if cx, cy, ok := canvas_cell(ed); ok {
		x, y = cx, cy
	}

	sel_drop(ed)
	sel_start(ed, {clamp(x, 0, side - w), clamp(y, 0, side - h), w, h})
	for j in 0..<h {
		for i in 0..<w {
			ed.lift[j * w + i] = ed.clip[j * ed.clip_w + i]
		}
	}
	ed.lifted = true
	sel_place(ed, u)
}