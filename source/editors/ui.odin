package editors

import "rico16:rico"

Rect :: struct {
	x, y, w, h: int,
}

SHEET :: Rect{0, 151, 256, 64}
PAGE_SPRITES :: 64
PAGES :: rico.MAX_SPRITES / PAGE_SPRITES
PAGE_LABELS := [PAGES]string{"1", "2", "3", "4", "5", "6", "7", "8"}

page_rect :: proc(i: int) -> Rect {
	return {8 + i * 12, 142, 11, 9}
}

@(private)
inside :: proc(ed: ^Editors, r: Rect) -> bool {
	m := ed.mouse
	return m.x >= r.x && m.y >= r.y && m.x < r.x + r.w && m.y < r.y + r.h
}

@(private)
pressed_on :: proc(ed: ^Editors, r: Rect) -> bool {
	return clicked(ed, .Left) && inside(ed, r)
}

@(private)
px :: proc(mem: ^rico.Memory, x, y: int, c, p: u8, clip: Rect) {
	w, h := rico.screen_size(mem)
	if x < max(clip.x, 0) || y < max(clip.y, 0) || x >= min(clip.x + clip.w, w) || y >= min(clip.y + clip.h, h) {
		return
	}

	mem.screen[y * w + x] = (p & 15) << 4 | (c & 15)
}

@(private)
fill_pal :: proc(mem: ^rico.Memory, r: Rect, c, p: u8) {
	for y in r.y..<r.y + r.h {
		for x in r.x..<r.x + r.w {
			px(mem, x, y, c, p, r)
		}
	}
}

@(private)
draw_sprite :: proc(ed: ^Editors, n, x, y, zoom: int, clip: Rect, solid := true) {
	s := &ed.rom.sprites[n]
	p := ed.rom.sprite_pal[n]

	for sy in 0..<rico.SPRITE_SIZE {
		for sx in 0..<rico.SPRITE_SIZE {
			c := s[sy * rico.SPRITE_SIZE + sx]
			if c == 0 && !solid {
				continue
			}

			for zy in 0..<zoom {
				for zx in 0..<zoom {
					px(ed.mem, x + sx * zoom + zx, y + sy * zoom + zy, c, p, clip)
				}
			}
		}
	}
}

@(private)
button :: proc(ed: ^Editors, r: Rect, label: string, on: bool, icon := Part.Icons, i := -1) {
	mem := ed.mem
	over := inside(ed, r)
	if over {
		ed.pointer = .Hand
	}

	if i >= 0 && cell(ed, icon, i, 1 if on else 0, r) {
		return
	}

	if has(ed, .Button) {
		row := 0
		if over {row = 1}
		if on {row = 2}
		hslice(mem, ed.skin[.Button], r.x, r.y, r.w, row, cell_size(ed, .Button).y)
	} else {
		rico.rectfill(mem, r.x, r.y, r.x + r.w - 1, r.y + r.h - 1, ACCENT if on else BAR)
	}

	tw := rico.text_width(mem, label)
	rico.print(mem, label, r.x + (r.w - tw) / 2, r.y + 1, BG if on else TEXT)
}

@(private)
frame :: proc(mem: ^rico.Memory, r: Rect, col: u8) {
	rico.rect(mem, r.x - 1, r.y - 1, r.x + r.w, r.y + r.h, col)
}

@(private)
sheet_update :: proc(ed: ^Editors) {
	m := ed.mouse

	if .Left in m.buttons && inside(ed, SHEET) {
		col := (m.x - SHEET.x) / rico.SPRITE_SIZE
		row := (m.y - SHEET.y) / rico.SPRITE_SIZE
		ed.sprite = ed.page * PAGE_SPRITES + row * rico.SHEET_COLS + col
	}

	for i in 0..<PAGES {
		if pressed_on(ed, page_rect(i)) {
			ed.page = i
		}
	}
}

@(private)
draw_sheet :: proc(ed: ^Editors) {
	mem := ed.mem

	for i in 0..<PAGE_SPRITES {
		x := SHEET.x + (i % rico.SHEET_COLS) * rico.SPRITE_SIZE
		y := SHEET.y + (i / rico.SHEET_COLS) * rico.SPRITE_SIZE
		draw_sprite(ed, ed.page * PAGE_SPRITES + i, x, y, 1, SHEET)
	}

	panel(ed, SHEET, false)

	if ed.sprite / PAGE_SPRITES == ed.page {
		i := ed.sprite % PAGE_SPRITES
		x := SHEET.x + (i % rico.SHEET_COLS) * rico.SPRITE_SIZE
		y := SHEET.y + (i / rico.SHEET_COLS) * rico.SPRITE_SIZE
		r := Rect{x, y, rico.SPRITE_SIZE, rico.SPRITE_SIZE}
		if !outline(ed, .Select, r) {
			frame(mem, r, ACCENT)
		}
	}

	for i in 0..<PAGES {
		button(ed, page_rect(i), PAGE_LABELS[i], i == ed.page)
	}
}