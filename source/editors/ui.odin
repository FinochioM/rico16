package editors

import "rico16:rico"

Rect :: struct {
	x, y, w, h: int,
}

SHEET :: Rect{0, 151, 256, 64}
PAGE_SPRITES :: 64
PAGES :: rico.MAX_SPRITES / PAGE_SPRITES
PAGE_ROWS :: PAGE_SPRITES / rico.SHEET_COLS
SHEET_ROWS :: rico.MAX_SPRITES / rico.SHEET_COLS
PAGE_LABELS := [PAGES]string{"1", "2", "3", "4", "5", "6", "7", "8"}

page_rect :: proc(ed: ^Editors, i: int) -> Rect {
	if ed.tab == .Sprite {
		return {PAGES_X + (i % 4) * 16, PAGES_Y + (i / 4) * 10, 15, 9}
	}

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
clip_frame :: proc(mem: ^rico.Memory, r, clip: Rect, col: u8) {
	x0, y0 := r.x - 1, r.y - 1
	x1, y1 := r.x + r.w, r.y + r.h

	for x in x0..=x1 {
		px(mem, x, y0, col, 0, clip)
		px(mem, x, y1, col, 0, clip)
	}
	for y in y0..=y1 {
		px(mem, x0, y, col, 0, clip)
		px(mem, x1, y, col, 0, clip)
	}
}

@(private)
sheet_cell :: proc(ed: ^Editors) -> int {
	col := (ed.mouse.x - SHEET.x) / rico.SPRITE_SIZE
	row := (ed.mouse.y - SHEET.y) / rico.SPRITE_SIZE
	return ed.page * PAGE_SPRITES + row * rico.SHEET_COLS + col
}

@(private)
sheet_update :: proc(ed: ^Editors) {
	m := ed.mouse

	if pressed_on(ed, SHEET) {
		ed.sheet_from = sheet_cell(ed)
		ed.sheet_drag = true
	}
	if .Left not_in m.buttons {
		ed.sheet_drag = false
	}

	if ed.sheet_drag && inside(ed, SHEET) {
		to := sheet_cell(ed)
		c0, r0 := ed.sheet_from % rico.SHEET_COLS, ed.sheet_from / rico.SHEET_COLS
		c1, r1 := to % rico.SHEET_COLS, to / rico.SHEET_COLS

		span := max(abs(c1 - c0), abs(r1 - r0)) + 1
		if span > 2 {
			ed.size = 4
		} else if span == 2 {
			ed.size = 2
		}

		ed.sprite = min(r0, r1) * rico.SHEET_COLS + min(c0, c1)
		block_clamp(ed)
	}

	if m.wheel != 0 && inside(ed, SHEET) {
		ed.page = clamp(ed.page - m.wheel, 0, PAGES - 1)
	}

	for i in 0..<PAGES {
		if pressed_on(ed, page_rect(ed, i)) {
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

	row := ed.sprite / rico.SHEET_COLS - ed.page * PAGE_ROWS
	if row < PAGE_ROWS && row + ed.size > 0 {
		S :: rico.SPRITE_SIZE
		x := SHEET.x + (ed.sprite % rico.SHEET_COLS) * S
		y := SHEET.y + row * S
		r := Rect{x, y, S * ed.size, S * ed.size}
		if ed.size > 1 || !outline(ed, .Select, r) {
			clip_frame(mem, r, {SHEET.x - 1, SHEET.y - 1, SHEET.w + 2, SHEET.h + 2}, ACCENT)
		}
	}

	for i in 0..<PAGES {
		if ed.tab == .Sprite {
			icon_button(ed, page_rect(ed, i), PAGE_LABELS[i], i == ed.page)
		} else {
			button(ed, page_rect(ed, i), PAGE_LABELS[i], i == ed.page)
		}
	}
}

@(private)
draw_block :: proc(ed: ^Editors, x, y, zoom: int, clip: Rect) {
	S :: rico.SPRITE_SIZE
	for j in 0..<ed.size {
		for i in 0..<ed.size {
			draw_sprite(ed, ed.sprite + j * rico.SHEET_COLS + i, x + i * S * zoom, y + j * S * zoom, zoom, clip)
		}
	}
}

@(private)
inset :: proc(ed: ^Editors, r: Rect) {
	if has(ed, LAYOUTS[ed.tab]) {
		return
	}

	mem := ed.mem
	rico.rectfill(mem, r.x - 1, r.y - 1, r.x + r.w - 1, r.y + r.h - 1, INK)
	rico.line(mem, r.x, r.y + r.h, r.x + r.w, r.y + r.h, DIM)
	rico.line(mem, r.x + r.w, r.y, r.x + r.w, r.y + r.h, DIM)
}

@(private)
text_button :: proc(ed: ^Editors, r: Rect, s: string, on: bool) {
	col: u8 = DIM
	if inside(ed, r) {
		ed.pointer = .Hand
		col = TEXT
	}
	if on {
		col = ON
	}

	rico.print(ed.mem, s, r.x, r.y, col)
}

@(private)
icon_button :: proc(ed: ^Editors, r: Rect, label: string, on: bool, i := -1) {
	mem := ed.mem
	over := inside(ed, r)
	if over {
		ed.pointer = .Hand
	}

	if on {
		rico.rectfill(mem, r.x, r.y, r.x + r.w - 1, r.y + r.h - 1, ON)
	} else if over {
		rico.rectfill(mem, r.x, r.y, r.x + r.w - 1, r.y + r.h - 1, BAR)
	}

	if i >= 0 && cell(ed, .Icons, i, 1 if on else 0, r) {
		return
	}

	tw := rico.text_width(mem, label)
	rico.print(mem, label, r.x + (r.w - tw) / 2, r.y + (r.h - rico.LINE_HEIGHT) / 2 + 1, BG if on else TEXT)
}