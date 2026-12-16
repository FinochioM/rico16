package editors

import "rico16:rico"

Rect :: struct {
	x, y, w, h: int,
}

SHEET :: Rect{0, 151, 256, 64}
MAP_SHEET :: Rect{0, 156, 256, 48}
PAGE_SPRITES :: 64
PAGES :: rico.MAX_SPRITES / PAGE_SPRITES
PAGE_ROWS :: PAGE_SPRITES / rico.SHEET_COLS
SHEET_ROWS :: rico.MAX_SPRITES / rico.SHEET_COLS
PAGE_LABELS := [PAGES]string{"1", "2", "3", "4", "5", "6", "7", "8"}
SLIDE_PAD :: 2
SLIDER_TEXT :: 1

page_rect :: proc(ed: ^Editors, i: int) -> Rect {
	if ed.tab == .Sprite {
		return {PAGES_X + (i % 4) * 18, PAGES_Y + (i / 4) * 13, 11, 12}
	}

	return {2 + i * 12, 142, 11, 12}
}

sheet_rect :: proc(ed: ^Editors) -> Rect {
	if ed.tab == .Map {
		return MAP_SHEET
	}

	return SHEET
}

@(private)
sheet_top :: proc(ed: ^Editors) -> int {
	if ed.tab == .Map {
		return ed.page * PAGE_ROWS + ed.sheet_scroll
	}

	return ed.page * PAGE_ROWS
}

@(private)
set_sheet_top :: proc(ed: ^Editors, top: int) {
	rows := sheet_rect(ed).h / rico.SPRITE_SIZE
	t := clamp(top, 0, SHEET_ROWS - rows)
	ed.page = t / PAGE_ROWS
	ed.sheet_scroll = t - ed.page * PAGE_ROWS
}

@(private)
sheet_show :: proc(ed: ^Editors) {
	rows := sheet_rect(ed).h / rico.SPRITE_SIZE
	row := ed.sprite / rico.SHEET_COLS
	top := sheet_top(ed)
	if row < top {
		top = row
	}
	if row >= top + rows {
		top = row - rows + 1
	}
	set_sheet_top(ed, top)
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
cpx :: proc(ed: ^Editors, x, y: int, c, p: u8, clip: Rect) {
	w, h := rico.screen_size(ed.mem)
	if x < max(clip.x, 0) || y < max(clip.y, 0) || x >= min(clip.x + clip.w, w) || y >= min(clip.y + clip.h, h) {
		return
	}

	ed.mem.screen[y * w + x] = (p & 15) << 4 | (c & 15)
	ed.content[y * w + x] = true
}

@(private)
fill_pal :: proc(ed: ^Editors, r: Rect, c, p: u8) {
	for y in r.y..<r.y + r.h {
		for x in r.x..<r.x + r.w {
			cpx(ed, x, y, c, p, r)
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
					cpx(ed, x + sx * zoom + zx, y + sy * zoom + zy, c, p, clip)
				}
			}
		}
	}
}

@(private)
old_button :: proc(ed: ^Editors, r: Rect, label: string, on: bool, icon: Part, i: int) {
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
button :: proc(ed: ^Editors, r: Rect, label: string, on: bool, icon := Part.Icons, i := -1) {
	if !has(ed, .Iconbutton) || icon != .Icons {
		old_button(ed, r, label, on, icon, i)
		return
	}

	icon_button(ed, r, label, on, i, true)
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
	r := sheet_rect(ed)
	col := (ed.mouse.x - r.x) / rico.SPRITE_SIZE
	row := (ed.mouse.y - r.y) / rico.SPRITE_SIZE
	return (sheet_top(ed) + row) * rico.SHEET_COLS + col
}

@(private)
sheet_update :: proc(ed: ^Editors) {
	m := ed.mouse
	sheet := sheet_rect(ed)

	if pressed_on(ed, sheet) {
		ed.sheet_from = sheet_cell(ed)
		ed.sheet_drag = true
	}
	if .Left not_in m.buttons {
		ed.sheet_drag = false
	}

	if ed.sheet_drag && inside(ed, sheet) {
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

	if m.wheel != 0 && inside(ed, sheet) {
		if ed.tab == .Map {
			set_sheet_top(ed, sheet_top(ed) - m.wheel)
		} else {
			ed.page = clamp(ed.page - m.wheel, 0, PAGES - 1)
		}
	}

	for i in 0..<PAGES {
		if pressed_on(ed, page_rect(ed, i)) {
			ed.page = i
			ed.sheet_scroll = 0
		}
	}
}

@(private)
draw_sheet :: proc(ed: ^Editors) {
	mem := ed.mem
	S :: rico.SPRITE_SIZE
	sheet := sheet_rect(ed)
	top := sheet_top(ed)
	rows := sheet.h / S

	for i in 0..<rows * rico.SHEET_COLS {
		x := sheet.x + (i % rico.SHEET_COLS) * S
		y := sheet.y + (i / rico.SHEET_COLS) * S
		draw_sprite(ed, top * rico.SHEET_COLS + i, x, y, 1, sheet)
	}

	panel(ed, sheet, false)

	row := ed.sprite / rico.SHEET_COLS - top
	if row < rows && row + ed.size > 0 {
		x := sheet.x + (ed.sprite % rico.SHEET_COLS) * S
		y := sheet.y + row * S
		r := Rect{x, y, S * ed.size, S * ed.size}
		if ed.size > 1 || !outline(ed, .Select, r) {
			clip_frame(mem, r, {sheet.x - 1, sheet.y - 1, sheet.w + 2, sheet.h + 2}, ACCENT)
		}
	}

	for i in 0..<PAGES {
		icon_button(ed, page_rect(ed, i), PAGE_LABELS[i], i == ed.page, int(Icon.Page_1) + i)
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
icon_button :: proc(ed: ^Editors, r: Rect, label: string, on: bool, i := -1, base := false) {
	mem := ed.mem
	over := inside(ed, r)
	if over {
		ed.pointer = .Hand
	}

	if has(ed, .Iconbutton) {
		h := cell_size(ed, .Iconbutton).y
		if on {
			rico.blit(mem, ed.skin[.Iconbutton], r.x, r.y, 0, h, r.w, h)
		} else if over {
			rico.blit(mem, ed.skin[.Iconbutton], r.x, r.y, 0, 0, r.w, h)
		} else if base {
			rico.blit(mem, ed.skin[.Iconbutton], r.x, r.y, 0, 2 * h, r.w, h)
		}
	} else if on {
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

@(private)
slider_value :: proc(ed: ^Editors, r: Rect, lo, hi, step: int) -> int {
	track := r.w - 2 * SLIDE_PAD - 1
	t := clamp(ed.mouse.x - r.x - SLIDE_PAD, 0, track)
	n := (hi - lo) / step
	return lo + (t * n + track / 2) / track * step
}

@(private)
slide :: proc(ed: ^Editors, id: int, r: Rect, v, lo, hi, step: int) -> (int, bool) {
	if pressed_on(ed, r) {
		ed.slider = id
		ed.slider_on = true
	}
	if ed.slider_on && ed.slider == id {
		return slider_value(ed, r, lo, hi, step), true
	}
	if ed.mouse.wheel != 0 && inside(ed, r) {
		return clamp(v + ed.mouse.wheel * step, lo, hi), true
	}

	return v, false
}

@(private)
draw_slider :: proc(ed: ^Editors, id: int, r: Rect, v, lo, hi: int, label := "") {
	mem := ed.mem
	track := r.w - 2 * SLIDE_PAD - 1
	if !has(ed, LAYOUTS[ed.tab]) {
		rico.line(mem, r.x + SLIDE_PAD, r.y + r.h / 2, r.x + SLIDE_PAD + track, r.y + r.h / 2, DIM)
	}
	if inside(ed, r) {
		ed.pointer = .Hand
	}

	kx := r.x + SLIDE_PAD + (clamp(v, lo, hi) - lo) * track / max(hi - lo, 1) - 1
	dragging := ed.slider_on && ed.slider == id

	if label != "" {
		tw := rico.text_width(mem, label)
		tx := r.x + SLIDE_PAD + 1
		if kx < tx + tw + 2 {
			tx = r.x + r.w - SLIDE_PAD - 1 - tw
		}
		rico.print(mem, label, tx, r.y, SLIDER_TEXT)
	}

	if has(ed, .Knob) {
		kw := cell_size(ed, .Knob).x
		rico.blit(mem, ed.skin[.Knob], kx, r.y, kw if dragging else 0, 0, kw, r.h)
	} else {
		rico.rectfill(mem, kx, r.y + 1, kx + 1, r.y + r.h - 2, ACCENT if dragging else BRIGHT)
	}
}

@(private)
slider_held :: proc(ed: ^Editors, id: int, r: Rect) -> bool {
	return inside(ed, r) || (ed.slider_on && ed.slider == id)
}