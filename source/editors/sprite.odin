package editors

import "core:fmt"
import "rico16:rico"

Tool :: enum u8 {
	Pen, Fill, Eraser, Select,
}

ZOOM :: 8
SWATCH :: 10
MAX_BLOCK :: 4
BLOCK_PIXELS :: MAX_BLOCK * rico.SPRITE_SIZE
MAX_BRUSH :: 4

OPTIONS :: Rect{1, 10, 254, 9}
TOOLBAR :: Rect{2, 22, 11, 4 * 12 - 1}
SWATCHES :: Rect{16, 22, 4 * SWATCH, 4 * SWATCH}
CANVAS :: Rect{59, 22, rico.SPRITE_SIZE * ZOOM, rico.SPRITE_SIZE * ZOOM}
PREVIEW :: Rect{191, 22, BLOCK_PIXELS, BLOCK_PIXELS}
PAGES_X :: 191
PAGES_Y :: 130

PEN :: Rect{2, 23, 11, 11}
FILL :: Rect{2, 35, 11, 11}
ERASER :: Rect{2, 47, 11, 11}
SELECT :: Rect{2, 59, 11, 11}
PAL_DOWN :: Rect{16, 65, 9, 9}
PAL_UP :: Rect{47, 65, 9, 9}
MIRROR_X :: Rect{97, 10, 11, 9}
MIRROR_Y :: Rect{109, 10, 11, 9}
GRID_TOGGLE :: Rect{125, 10, 11, 9}
FLIP_H :: Rect{141, 10, 11, 9}
FLIP_V :: Rect{153, 10, 11, 9}
ROTATE :: Rect{165, 10, 11, 9}
COLORS :: Rect{16, 78, 40, 29}
FLAGS_X :: 191
FLAGS_Y :: 90

SIZE_LABELS := [3]string{"16", "32", "64"}
BRUSH_LABELS := [MAX_BRUSH]string{"1", "2", "3", "4"}
FLAG_LABELS := [8]string{"0", "1", "2", "3", "4", "5", "6", "7"}
CHANNEL_NAMES := [3]string{"r", "g", "b"}

NEIGHBOURS := [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}

@(private)
swatch_rect :: proc(c: int) -> Rect {
	return {SWATCHES.x + (c % 4) * SWATCH, SWATCHES.y + (c / 4) * SWATCH, SWATCH, SWATCH}
}

size_rect :: proc(i: int) -> Rect {
	return {2 + i * 12, 10, 11, 9}
}

brush_rect :: proc(i: int) -> Rect {
	return {43 + i * 12, 10, 11, 9}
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
	if !inside(ed, CANVAS) {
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

	if .Left not_in m.buttons || !inside(ed, CANVAS) {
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

	if .Left in m.buttons && inside(ed, SWATCHES) {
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
	for b in 0..<8 {
		if pressed_on(ed, flag_rect(b)) {
			block_flag(ed, u, b, f & (1 << uint(b)) == 0)
		}
	}

	step := 1
	if .Shift in input.mods {
		step = 4
	}
	rgb := ed.rom.palettes[p][ed.color]
	for ch in 0..<3 {
		v := rico.channel15(rgb, ch)
		if pressed_on(ed, channel_rect(ch, false)) {
			set_channel(ed, u, int(p), int(ed.color), ch, v - step)
		}
		if pressed_on(ed, channel_rect(ch, true)) {
			set_channel(ed, u, int(p), int(ed.color), ch, v + step)
		}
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
	inset(ed, PREVIEW)
	inset(ed, COLORS)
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
		fill_pal(mem, swatch_rect(c), u8(c), p)
	}
	panel(ed, SWATCHES, false)
	if !outline(ed, .Swatch, swatch_rect(int(ed.color))) {
		frame(mem, swatch_rect(int(ed.color)), ACCENT)
	}

	icon_button(ed, PAL_DOWN, "-", false, int(Icon.Minus))
	icon_button(ed, PAL_UP, "+", false, int(Icon.Plus))
	label := fmt.tprintf("pal %d", p)
	rico.print(mem, label, (PAL_DOWN.x + PAL_DOWN.w + PAL_UP.x) / 2 - rico.text_width(mem, label) / 2, PAL_DOWN.y + 1, TEXT)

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

	rgb := ed.rom.palettes[p][ed.color]
	for ch in 0..<3 {
		down := channel_rect(ch, false)
		up := channel_rect(ch, true)
		value := fmt.tprintf("%d", rico.channel15(rgb, ch))
		vx := (down.x + down.w + up.x) / 2 - rico.text_width(mem, value) / 2

		rico.print(mem, CHANNEL_NAMES[ch], COLORS.x + 3, up.y, DIM)
		text_button(ed, down, "<", false)
		text_button(ed, up, ">", false)
		rico.print(mem, value, vx, up.y, TEXT)
	}

	f := ed.rom.sprite_flags[ed.sprite]
	for b in 0..<8 {
		icon_button(ed, flag_rect(b), FLAG_LABELS[b], f & (1 << uint(b)) != 0, int(Icon.Flag_0) + b)
	}


	draw_block(ed, PREVIEW.x, PREVIEW.y, 1, PREVIEW)
	if 3 * side + 4 <= PREVIEW.w {
		draw_block(ed, PREVIEW.x + side + 4, PREVIEW.y, 2, PREVIEW)
	}

	draw_sheet(ed)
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
					fill_pal(ed.mem, {CANVAS.x + mx * zoom, CANVAS.y + my * zoom, zoom, zoom}, c, ed.rom.sprite_pal[n])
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

flag_rect :: proc(i: int) -> Rect {
	return {FLAGS_X + (i % 4) * 16, FLAGS_Y + (i / 4) * 10, 15, 9}
}

channel_rect :: proc(ch: int, up: bool) -> Rect {
	y := COLORS.y + 2 + ch * 9
	if up {
		return {COLORS.x + 33, y, 5, rico.LINE_HEIGHT}
	}

	return {COLORS.x + 13, y, 5, rico.LINE_HEIGHT}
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