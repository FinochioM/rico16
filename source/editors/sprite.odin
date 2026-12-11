package editors

import "core:fmt"
import "rico16:rico"

Tool :: enum u8 {
	Pen, Fill, Eraser, Select,
}

ZOOM :: 8
SWATCH :: 16
MAX_BLOCK :: 4
BLOCK_PIXELS :: MAX_BLOCK * rico.SPRITE_SIZE
MAX_BRUSH :: 4

OPTIONS :: Rect{1, 9, 254, 11}
TOOLBAR :: Rect{2, 26, 11, 4 * 13 - 1}
SWATCHES :: Rect{190, 22, 4 * SWATCH, 4 * SWATCH}
CANVAS :: Rect{59, 22, rico.SPRITE_SIZE * ZOOM, rico.SPRITE_SIZE * ZOOM}
PAGES_X :: 190
PAGES_Y :: 106

PEN :: Rect{2, 26, 11, 12}
FILL :: Rect{2, 39, 11, 12}
ERASER :: Rect{2, 52, 11, 12}
SELECT :: Rect{2, 65, 11, 12}
PAL_DOWN :: Rect{190, 89, 11, 12}
PAL_UP :: Rect{243, 89, 11, 12}
PAL_VALUE :: Rect{202, 89, 40, 11}
MIRROR_X :: Rect{94, 9, 11, 12}
MIRROR_Y :: Rect{106, 9, 11, 12}
GRID_TOGGLE :: Rect{122, 9, 11, 12}
FLIP_H :: Rect{138, 9, 11, 12}
FLIP_V :: Rect{150, 9, 11, 12}
ROTATE :: Rect{162, 9, 11, 12}
PREVIEW_TOGGLE :: Rect{178, 9, 11, 12}
FLAGS_BUTTON :: Rect{190, 9, 11, 12}
COLOR_SWATCH :: Rect{17, 23, 40, 12}
SLIDER_PAD :: 4

SIZE_LABELS := [3]string{"16", "32", "64"}
BRUSH_LABELS := [MAX_BRUSH]string{"1", "2", "3", "4"}
FLAG_LABELS := [8]string{"0", "1", "2", "3", "4", "5", "6", "7"}

NEIGHBOURS := [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}

@(private)
swatch_rect :: proc(c: int) -> Rect {
	return {SWATCHES.x + (c % 4) * SWATCH, SWATCHES.y + (c / 4) * SWATCH, SWATCH, SWATCH}
}

size_rect :: proc(i: int) -> Rect {
		return {2 + i * 12, 9, 11, 12}
}

brush_rect :: proc(i: int) -> Rect {
	return {42 + i * 12, 9, 11, 12}
}

slider_rect :: proc(ch: int) -> Rect {
	return {17, 38 + ch * 10, 40, 7}
}

@(private)
preview_rect :: proc(ed: ^Editors) -> Rect {
	s, top, bottom := window_edges(ed)
	side := rico.SPRITE_SIZE * ed.size
	return {ed.preview_at.x, ed.preview_at.y, side + 2 * s, side + top + bottom}
}

@(private)
flags_win :: proc(ed: ^Editors) -> Rect {
	s, top, bottom := window_edges(ed)
	w := 2 * s + 4 * 12 - 1
	sw, _ := rico.screen_size(ed.mem)
	return {min(186, sw - w), 22, w, top + bottom + 2 * 13 - 1}
}

@(private)
preview_clamp :: proc(ed: ^Editors) {
	r := preview_rect(ed)
	ed.preview_at.x = clamp(ed.preview_at.x, CANVAS.x, CANVAS.x + CANVAS.w - r.w)
	ed.preview_at.y = clamp(ed.preview_at.y, CANVAS.y, CANVAS.y + CANVAS.h - r.h)
}

@(private)
canvas_free :: proc(ed: ^Editors) -> bool {
	if !inside(ed, CANVAS) || ed.ui_hold {
		return false
	}
	if ed.preview_on && inside(ed, preview_rect(ed)) {
		return false
	}
	if ed.flags_open && inside(ed, flags_win(ed)) {
		return false
	}

	return true
}

@(private)
block_clamp :: proc(ed: ^Editors) {
	col := clamp(ed.sprite % rico.SHEET_COLS, 0, rico.SHEET_COLS - ed.size)
	row := clamp(ed.sprite / rico.SHEET_COLS, 0, SHEET_ROWS - ed.size)
	ed.sprite = row * rico.SHEET_COLS + col
}

@(private)
set_size :: proc(ed: ^Editors, size: int) {
	ed.size = clamp(size, 1, MAX_BLOCK)
	block_clamp(ed)
}

@(private)
block_pixel :: proc(ed: ^Editors, x, y: int) -> (n, i: int) {
	S :: rico.SPRITE_SIZE
	n = ed.sprite + (y / S) * rico.SHEET_COLS + x / S
	i = (y % S) * S + x % S
	return
}

@(private)
canvas_cell :: proc(ed: ^Editors) -> (x, y: int, ok: bool) {
	if !canvas_free(ed) {
		return
	}

	zoom := ZOOM / ed.size
	return (ed.mouse.x - CANVAS.x) / zoom, (ed.mouse.y - CANVAS.y) / zoom, true
}

@(private)
sprite_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse

	u := &ed.sprite_undo
	side := rico.SPRITE_SIZE * ed.size

	sel_check(ed)
	art_keys(ed, u, input)
	if input.shortcut == 'z' || input.shortcut == 'y' {
		sel_drop(ed)
	}
	if clicked(ed, .Left) || input.shortcut != 0 || k != {} || input.typed != "" {
		art_begin(u)
	}

	if .Left not_in m.buttons {
		ed.ui_hold = false
		ed.preview_drag = false
		ed.slider_on = false
	}

	if pressed_on(ed, FLAGS_BUTTON) {
		ed.flags_open = !ed.flags_open
	} else if ed.flags_open && pressed_on(ed, window_close(ed, flags_win(ed))) {
		ed.flags_open = false
		ed.ui_hold = true
	} else if ed.flags_open && clicked(ed, .Left) && !inside(ed, flags_win(ed)) {
		ed.flags_open = false
		ed.ui_hold = true
	}

	preview_clamp(ed)
	if ed.preview_on && clicked(ed, .Left) && inside(ed, preview_rect(ed)) && !(ed.flags_open && inside(ed, flags_win(ed))) {
		r := preview_rect(ed)
		_, top, _ := window_edges(ed)
		if inside(ed, window_close(ed, r)) {
			ed.preview_on = false
		} else if m.y < r.y + top {
			ed.preview_drag = true
			ed.preview_grab = {m.x - r.x, m.y - r.y}
		}
		ed.ui_hold = true
	}
	if ed.preview_drag {
		ed.preview_at = {m.x - ed.preview_grab.x, m.y - ed.preview_grab.y}
		preview_clamp(ed)
	}

	dx, dy := 0, 0
	if .Left in k {dx -= 1}
	if .Right in k {dx += 1}
	if .Up in k {dy -= 1}
	if .Down in k {dy += 1}

	if (dx != 0 || dy != 0) && .Shift in input.mods {
		transform(ed, u, .Wrap, dx, dy)
	} else if (dx != 0 || dy != 0) && ed.sel_on {
		sel_move(ed, u, ed.sel.x + dx, ed.sel.y + dy)
	} else if dx != 0 || dy != 0 {
		col := clamp(ed.sprite % rico.SHEET_COLS + dx, 0, rico.SHEET_COLS - 1)
		row := clamp(ed.sprite / rico.SHEET_COLS + dy, 0, SHEET_ROWS - 1)
		ed.sprite = row * rico.SHEET_COLS + col
		block_clamp(ed)
		ed.page = ed.sprite / PAGE_SPRITES
	}

	switch input.shortcut {
	case 'a':
		sel_drop(ed)
		sel_start(ed, {0, 0, side, side})
	case 'c':
		sel_copy(ed)
	case 'x':
		sel_copy(ed)
		sel_delete(ed, u)
	case 'v':
		sel_paste(ed, u)
	}
	if .Delete in k {
		sel_delete(ed, u)
	}

	for ch in input.typed {
		switch ch {
		case '-':
			set_size(ed, ed.size * 2)
		case '=':
			set_size(ed, ed.size / 2)
		case 'g':
			ed.grid = !ed.grid
		case '1':
			ed.tool = .Pen
		case '2':
			ed.tool = .Fill
		case '3':
			ed.tool = .Eraser
		case '4':
			ed.tool = .Select
		case '[':
			ed.brush = max(ed.brush - 1, 1)
		case ']':
			ed.brush = min(ed.brush + 1, MAX_BRUSH)
		case 'x':
			ed.mirror_x = !ed.mirror_x
		case 'y':
			ed.mirror_y = !ed.mirror_y
		case 'h':
			transform(ed, u, .Flip_H)
		case 'v':
			transform(ed, u, .Flip_V)
		case 'r':
			transform(ed, u, .Rotate)
		}
	}

	if m.wheel > 0 && inside(ed, CANVAS) {
		set_size(ed, ed.size / 2)
	}
	if m.wheel < 0 && inside(ed, CANVAS) {
		set_size(ed, ed.size * 2)
	}

	if ed.tool == .Select {
		sel_mouse(ed, u)
	}

	if .Left not_in m.buttons || !canvas_free(ed) {
		ed.stroke = false
	}

	if x, y, ok := canvas_cell(ed); ok {
		n, i := block_pixel(ed, x, y)

		if .Right in m.buttons {
			ed.color = ed.rom.sprites[n][i]
		} else if .Left in m.buttons {
			switch ed.tool {
			case .Pen, .Eraser:
				if !ed.stroke {
					if .Shift not_in input.mods || !ed.line_set {
						ed.line_from = {x, y}
					}
					ed.stroke = true
				}
				stamp_line(ed, u, ed.line_from.x, ed.line_from.y, x, y, tool_color(ed), false)
				ed.line_from = {x, y}
				ed.line_set = true
			case .Fill:
				if clicked(ed, .Left) {
					if .Ctrl in input.mods {
						block_replace(ed, u, x, y)
					} else {
						block_fill(ed, u, x, y)
					}
				}
			case .Select:
			}
		}
	}

	if .Left in m.buttons && inside(ed, SWATCHES) && !ed.ui_hold && !(ed.flags_open && inside(ed, flags_win(ed))) {
		ed.color = u8((m.y - SWATCHES.y) / SWATCH * 4 + (m.x - SWATCHES.x) / SWATCH)
	}

	n := ed.sprite
	p := ed.rom.sprite_pal[n]
	if pressed_on(ed, PAL_DOWN) {
		block_pal(ed, u, int((p - 1) & 15))
	}
	if pressed_on(ed, PAL_UP) {
		block_pal(ed, u, int((p + 1) & 15))
	}

	f := ed.rom.sprite_flags[n]
	if ed.flags_open {
		for b in 0..<8 {
			if pressed_on(ed, flag_rect(ed, b)) {
				block_flag(ed, u, b, f & (1 << uint(b)) == 0)
			}
		}
	}

	rgb := ed.rom.palettes[p][ed.color]
	for ch in 0..<3 {
		r := slider_rect(ch)
		v := rico.channel15(rgb, ch)
		if pressed_on(ed, r) {
			ed.slider = ch
			ed.slider_on = true
		}
		if ed.slider_on && ed.slider == ch {
			set_channel(ed, u, int(p), int(ed.color), ch, clamp(m.x - r.x - SLIDER_PAD, 0, 31))
		} else if m.wheel != 0 && inside(ed, r) {
			art_begin(u)
			set_channel(ed, u, int(p), int(ed.color), ch, clamp(v + m.wheel, 0, 31))
		}
	}

	if pressed_on(ed, PREVIEW_TOGGLE) {
		ed.preview_on = !ed.preview_on
	}

	if pressed_on(ed, PEN) {
		ed.tool = .Pen
	}
	if pressed_on(ed, FILL) {
		ed.tool = .Fill
	}
	if pressed_on(ed, ERASER) {
		ed.tool = .Eraser
	}
	if pressed_on(ed, SELECT) {
		ed.tool = .Select
	}

	for i in 0..<len(SIZE_LABELS) {
		if pressed_on(ed, size_rect(i)) {
			set_size(ed, 1 << uint(i))
		}
	}
	if pressed_on(ed, GRID_TOGGLE) {
		ed.grid = !ed.grid
	}

	if pressed_on(ed, FLIP_H) {
		transform(ed, u, .Flip_H)
	}
	if pressed_on(ed, FLIP_V) {
		transform(ed, u, .Flip_V)
	}
	if pressed_on(ed, ROTATE) {
		transform(ed, u, .Rotate)
	}


	if pressed_on(ed, MIRROR_X) {
		ed.mirror_x = !ed.mirror_x
	}
	if pressed_on(ed, MIRROR_Y) {
		ed.mirror_y = !ed.mirror_y
	}
	for i in 0..<MAX_BRUSH {
		if pressed_on(ed, brush_rect(i)) {
			ed.brush = i + 1
		}
	}

	sheet_update(ed)
	sel_check(ed)
}

@(private)
block_fill :: proc(ed: ^Editors, u: ^Art_Undo, x, y: int) {
	side := rico.SPRITE_SIZE * ed.size
	pixels: [BLOCK_PIXELS * BLOCK_PIXELS]u8

	for by in 0..<side {
		for bx in 0..<side {
			n, i := block_pixel(ed, bx, by)
			pixels[by * side + bx] = ed.rom.sprites[n][i]
		}
	}

	flood_fill(pixels[:side * side], side, x, y, ed.color)

	for by in 0..<side {
		for bx in 0..<side {
			n, i := block_pixel(ed, bx, by)
			art_set(ed, u, .Pixel, n, i, int(pixels[by * side + bx]))
		}
	}
}

@(private)
flood_fill :: proc(s: []u8, side, x, y: int, c: u8) {
	old := s[y * side + x]
	if old == c {
		return
	}

	stack: [BLOCK_PIXELS * BLOCK_PIXELS][2]int
	top := 1
	stack[0] = {x, y}
	s[y * side + x] = c

	for top > 0 {
		top -= 1
		at := stack[top]

		for d in NEIGHBOURS {
			nx, ny := at.x + d.x, at.y + d.y
			if nx < 0 || ny < 0 || nx >= side || ny >= side || s[ny * side + nx] != old {
				continue
			}

			s[ny * side + nx] = c
			stack[top] = {nx, ny}
			top += 1
		}
	}
}

@(private)
sprite_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	p := ed.rom.sprite_pal[ed.sprite]
	zoom := ZOOM / ed.size
	side := rico.SPRITE_SIZE * ed.size

	inset(ed, OPTIONS)
	inset(ed, TOOLBAR)
	inset(ed, SWATCHES)
	inset(ed, CANVAS)
	inset(ed, COLOR_SWATCH)
	separator(ed, brush_rect(0).x - 3)
	separator(ed, MIRROR_X.x - 3)
	separator(ed, GRID_TOGGLE.x - 3)
	separator(ed, FLIP_H.x - 3)

	draw_block(ed, CANVAS.x, CANVAS.y, zoom, CANVAS)

	if ed.grid {
		for i in 1..<ed.size {
			g := i * rico.SPRITE_SIZE * zoom
			rico.line(mem, CANVAS.x + g, CANVAS.y, CANVAS.x + g, CANVAS.y + CANVAS.h - 1, DIM)
			rico.line(mem, CANVAS.x, CANVAS.y + g, CANVAS.x + CANVAS.w - 1, CANVAS.y + g, DIM)
		}
	}

	if ed.mirror_x {
		mx := CANVAS.x + CANVAS.w / 2
		rico.line(mem, mx, CANVAS.y, mx, CANVAS.y + CANVAS.h - 1, ACCENT)
	}
	if ed.mirror_y {
		my := CANVAS.y + CANVAS.h / 2
		rico.line(mem, CANVAS.x, my, CANVAS.x + CANVAS.w - 1, my, ACCENT)
	}

	if ed.sel_on {
		sr := Rect{CANVAS.x + ed.sel.x * zoom, CANVAS.y + ed.sel.y * zoom, ed.sel.w * zoom, ed.sel.h * zoom}
		clip_frame(mem, {sr.x + 1, sr.y + 1, sr.w - 2, sr.h - 2}, CANVAS, BRIGHT)
	}

	if x, y, ok := canvas_cell(ed); ok {
		b := ed.brush
		if ed.tool == .Fill || ed.tool == .Select {
			b = 1
		}

		if (ed.tool == .Pen || ed.tool == .Eraser) && .Shift in ed.mods && ed.line_set && .Left not_in ed.mouse.buttons {
			stamp_line(ed, nil, ed.line_from.x, ed.line_from.y, x, y, tool_color(ed), true)
		}

		cx := CANVAS.x + (x - (b - 1) / 2) * zoom
		cy := CANVAS.y + (y - (b - 1) / 2) * zoom
		w := b * zoom
		if zoom != ZOOM || b != 1 || !outline(ed, .Pixel, {cx, cy, zoom, zoom}) {
			clip_frame(mem, {cx + 1, cy + 1, w - 2, w - 2}, CANVAS, ACCENT)
		}
	}

	for c in 0..<16 {
		fill_pal(ed, swatch_rect(c), u8(c), p)
	}
	panel(ed, SWATCHES, false)
	if !outline(ed, .Swatch, swatch_rect(int(ed.color))) {
		frame(mem, swatch_rect(int(ed.color)), ACCENT)
	}

	icon_button(ed, PAL_DOWN, "-", false, int(Icon.Minus))
	icon_button(ed, PAL_UP, "+", false, int(Icon.Plus))
	label := fmt.tprintf("%d", p)
	rico.print(mem, label, PAL_VALUE.x + (PAL_VALUE.w - rico.text_width(mem, label)) / 2, PAL_VALUE.y + (PAL_VALUE.h - rico.LINE_HEIGHT) / 2 + 1, TEXT)

	icon_button(ed, PEN, "p", ed.tool == .Pen, int(Icon.Pen))
	icon_button(ed, FILL, "f", ed.tool == .Fill, int(Icon.Fill))
	icon_button(ed, ERASER, "e", ed.tool == .Eraser, int(Icon.Eraser))
	icon_button(ed, SELECT, "s", ed.tool == .Select, int(Icon.Select))

	for i in 0..<len(SIZE_LABELS) {
		icon_button(ed, size_rect(i), SIZE_LABELS[i], ed.size == 1 << uint(i), int(Icon.Size_16) + i)
	}
	icon_button(ed, GRID_TOGGLE, "#", ed.grid, int(Icon.Grid))

	icon_button(ed, FLIP_H, "h", false, int(Icon.Flip_H))
	icon_button(ed, FLIP_V, "v", false, int(Icon.Flip_V))
	icon_button(ed, ROTATE, "r", false, int(Icon.Rotate))

	icon_button(ed, MIRROR_X, "x", ed.mirror_x, int(Icon.Mirror_X))
	icon_button(ed, MIRROR_Y, "y", ed.mirror_y, int(Icon.Mirror_Y))
	for i in 0..<MAX_BRUSH {
		icon_button(ed, brush_rect(i), BRUSH_LABELS[i], ed.brush == i + 1, int(Icon.Brush_1) + i)
	}

	icon_button(ed, PREVIEW_TOGGLE, "p", ed.preview_on, int(Icon.Preview))
	icon_button(ed, FLAGS_BUTTON, "f", ed.flags_open, int(Icon.Flags))

	fill_pal(ed, COLOR_SWATCH, ed.color, p)
	rgb := ed.rom.palettes[p][ed.color]
	for ch in 0..<3 {
		r := slider_rect(ch)
		if !has(ed, .Layout_Sprite) {
			rico.line(mem, r.x + SLIDER_PAD, r.y + r.h / 2, r.x + SLIDER_PAD + 31, r.y + r.h / 2, DIM)
		}
		if inside(ed, r) {
			ed.pointer = .Hand
		}

		kx := r.x + SLIDER_PAD + rico.channel15(rgb, ch) - 1
		dragging := ed.slider_on && ed.slider == ch
		if has(ed, .Knob) {
			kw := cell_size(ed, .Knob).x
			rico.blit(mem, ed.skin[.Knob], kx, r.y, kw if dragging else 0, 0, kw, r.h)
		} else {
			rico.rectfill(mem, kx, r.y, kx + 2, r.y + r.h - 1, ACCENT if dragging else BRIGHT)
		}
	}

	draw_sheet(ed)

	if ed.preview_on {
		r := preview_rect(ed)
		s, top, _ := window_edges(ed)
		window(ed, r)
		draw_block(ed, r.x + s, r.y + top, 1, {r.x + s, r.y + top, side, side})
		if inside(ed, {r.x, r.y, r.w, top}) {
			ed.pointer = .Hand
		}
	}

	if ed.flags_open {
		window(ed, flags_win(ed))
		f := ed.rom.sprite_flags[ed.sprite]
		for b in 0..<8 {
			icon_button(ed, flag_rect(ed, b), FLAG_LABELS[b], f & (1 << uint(b)) != 0, int(Icon.Flag_0) + b, true)
		}
	}
}

@(private)
sprite_status :: proc(ed: ^Editors) -> string {
	side := rico.SPRITE_SIZE * ed.size
	text := fmt.tprintf("sprite %d  %dx%d  c %d", ed.sprite, side, side, ed.color)
	if x, y, ok := canvas_cell(ed); ok {
		text = fmt.tprintf("sprite %d  %dx%d  x %d y %d  c %d", ed.sprite, side, side, x, y, ed.color)
	}
	if ed.sel_on {
		text = fmt.tprintf("%s  sel %dx%d", text, ed.sel.w, ed.sel.h)
	}
	rgb := ed.rom.palettes[ed.rom.sprite_pal[ed.sprite]][ed.color]
	for ch in 0..<3 {
		if inside(ed, slider_rect(ch)) || (ed.slider_on && ed.slider == ch) {
			text = fmt.tprintf("c %d  r %d g %d b %d", ed.color, rico.channel15(rgb, 0), rico.channel15(rgb, 1), rico.channel15(rgb, 2))
		}
	}
	if ed.flags_open {
		for b in 0..<8 {
			if inside(ed, flag_rect(ed, b)) {
				text = fmt.tprintf("sprite %d  flag %d", ed.sprite, b)
			}
		}
	}

	return text
}

@(private)
tool_color :: proc(ed: ^Editors) -> u8 {
	if ed.tool == .Eraser {
		return 0
	}

	return ed.color
}

@(private)
stamp :: proc(ed: ^Editors, u: ^Art_Undo, x, y: int, c: u8, preview: bool) {
	side := rico.SPRITE_SIZE * ed.size
	zoom := ZOOM / ed.size
	x0 := x - (ed.brush - 1) / 2
	y0 := y - (ed.brush - 1) / 2

	for by in y0..<y0 + ed.brush {
		for bx in x0..<x0 + ed.brush {
			for m in 0..<4 {
				mx, my := bx, by
				if m & 1 != 0 {
					if !ed.mirror_x {
						continue
					}
					mx = side - 1 - bx
				}
				if m & 2 != 0 {
					if !ed.mirror_y {
						continue
					}
					my = side - 1 - by
				}
				if mx < 0 || my < 0 || mx >= side || my >= side {
					continue
				}

				n, i := block_pixel(ed, mx, my)
				if preview {
					fill_pal(ed, {CANVAS.x + mx * zoom, CANVAS.y + my * zoom, zoom, zoom}, c, ed.rom.sprite_pal[n])
				} else {
					art_set(ed, u, .Pixel, n, i, int(c))
				}
			}
		}
	}
}

@(private)
stamp_line :: proc(ed: ^Editors, u: ^Art_Undo, x0, y0, x1, y1: int, c: u8, preview: bool) {
	dx := abs(x1 - x0)
	dy := -abs(y1 - y0)
	sx := 1 if x0 < x1 else -1
	sy := 1 if y0 < y1 else -1
	err := dx + dy
	x, y := x0, y0

	for {
		stamp(ed, u, x, y, c, preview)
		if x == x1 && y == y1 {
			break
		}

		e2 := 2 * err
		if e2 >= dy {
			err += dy
			x += sx
		}
		if e2 <= dx {
			err += dx
			y += sy
		}
	}
}

@(private)
block_replace :: proc(ed: ^Editors, u: ^Art_Undo, x, y: int) {
	side := rico.SPRITE_SIZE * ed.size
	n, i := block_pixel(ed, x, y)
	old := ed.rom.sprites[n][i]

	for by in 0..<side {
		for bx in 0..<side {
			bn, bi := block_pixel(ed, bx, by)
			if ed.rom.sprites[bn][bi] == old {
				art_set(ed, u, .Pixel, bn, bi, int(ed.color))
			}
		}
	}
}

@(private)
separator :: proc(ed: ^Editors, x: int) {
	if has(ed, LAYOUTS[ed.tab]) {
		return
	}

	rico.line(ed.mem, x, OPTIONS.y + 1, x, OPTIONS.y + OPTIONS.h - 2, DIM)
}

flag_rect :: proc(ed: ^Editors, i: int) -> Rect {
	r := flags_win(ed)
	side, top, _ := window_edges(ed)
	return {r.x + side + (i % 4) * 12, r.y + top + (i / 4) * 13, 11, 12}
}

@(private)
block_pal :: proc(ed: ^Editors, u: ^Art_Undo, p: int) {
	for j in 0..<ed.size {
		for i in 0..<ed.size {
			art_set(ed, u, .Pal, ed.sprite + j * rico.SHEET_COLS + i, 0, p)
		}
	}
}

@(private)
block_flag :: proc(ed: ^Editors, u: ^Art_Undo, b: int, on: bool) {
	bit := u8(1) << uint(b)
	for j in 0..<ed.size {
		for i in 0..<ed.size {
			n := ed.sprite + j * rico.SHEET_COLS + i
			f := ed.rom.sprite_flags[n]
			if on {
				f |= bit
			} else {
				f &~= bit
			}
			art_set(ed, u, .Flag, n, 0, int(f))
		}
	}
}

@(private)
set_channel :: proc(ed: ^Editors, u: ^Art_Undo, p, c, ch, v: int) {
	rgb := ed.rom.palettes[p][c]
	rgb5: [3]int
	for i in 0..<3 {
		rgb5[i] = rico.channel15(rgb, i)
	}
	rgb5[ch] = v

	art_set(ed, u, .Color, p, c, int(rico.rgb15(rgb5[0], rgb5[1], rgb5[2])))
}