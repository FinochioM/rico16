package editors

import "core:fmt"
import "rico16:rico"

Tool :: enum u8 {
	Pen, Fill, Eraser,
}

ZOOM :: 8
SWATCH :: 11
MAX_BLOCK :: 4
BLOCK_PIXELS :: MAX_BLOCK * rico.SPRITE_SIZE

CANVAS :: Rect{8, 12, rico.SPRITE_SIZE * ZOOM, rico.SPRITE_SIZE * ZOOM}
PEN :: Rect{144, 12, 11, 9}
FILL :: Rect{156, 12, 11, 9}
ERASER :: Rect{168, 12, 11, 9}
SWATCHES :: Rect{144, 26, 4 * SWATCH, 4 * SWATCH}
PAL_DOWN :: Rect{144, 74, 11, 9}
PAL_UP :: Rect{177, 74, 11, 9}
PREVIEW :: Rect{191, 26, BLOCK_PIXELS, BLOCK_PIXELS}
GRID_TOGGLE :: Rect{168, 104, 11, 9}

SIZE_LABELS := [3]string{"16", "32", "64"}

NEIGHBOURS := [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}

@(private)
swatch_rect :: proc(c: int) -> Rect {
	return {SWATCHES.x + (c % 4) * SWATCH, SWATCHES.y + (c / 4) * SWATCH, SWATCH, SWATCH}
}

size_rect :: proc(i: int) -> Rect {
	return {144 + i * 12, 92, 11, 9}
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

	dx, dy := 0, 0
	if .Left in k {dx -= 1}
	if .Right in k {dx += 1}
	if .Up in k {dy -= 1}
	if .Down in k {dy += 1}

	if dx != 0 || dy != 0 {
		col := clamp(ed.sprite % rico.SHEET_COLS + dx, 0, rico.SHEET_COLS - 1)
		row := clamp(ed.sprite / rico.SHEET_COLS + dy, 0, SHEET_ROWS - 1)
		ed.sprite = row * rico.SHEET_COLS + col
		block_clamp(ed)
		ed.page = ed.sprite / PAGE_SPRITES
	}

	for ch in input.typed {
		switch ch {
		case '-':
			set_size(ed, ed.size * 2)
		case '=':
			set_size(ed, ed.size / 2)
		case 'g':
			ed.grid = !ed.grid
		}
	}

	if m.wheel > 0 && inside(ed, CANVAS) {
		set_size(ed, ed.size / 2)
	}
	if m.wheel < 0 && inside(ed, CANVAS) {
		set_size(ed, ed.size * 2)
	}

	u := &ed.sprite_undo
	art_keys(ed, u, input)
	if clicked(ed, .Left) {
		art_begin(u)
	}

	if x, y, ok := canvas_cell(ed); ok {
		n, i := block_pixel(ed, x, y)

		if .Right in m.buttons {
			ed.color = ed.rom.sprites[n][i]
		} else if .Left in m.buttons {
			switch ed.tool {
			case .Pen:
				art_set(ed, u, .Pixel, n, i, int(ed.color))
			case .Fill:
				if clicked(ed, .Left) {
					block_fill(ed, u, x, y)
				}
			case .Eraser:
				art_set(ed, u, .Pixel, n, i, 0)
			}
		}
	}

	if .Left in m.buttons && inside(ed, SWATCHES) {
		ed.color = u8((m.y - SWATCHES.y) / SWATCH * 4 + (m.x - SWATCHES.x) / SWATCH)
	}

	n := ed.sprite
	p := ed.rom.sprite_pal[n]
	if pressed_on(ed, PAL_DOWN) {
		art_set(ed, u, .Pal, n, 0, int((p - 1) & 15))
	}
	if pressed_on(ed, PAL_UP) {
		art_set(ed, u, .Pal, n, 0, int((p + 1) & 15))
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

	for i in 0..<len(SIZE_LABELS) {
		if pressed_on(ed, size_rect(i)) {
			set_size(ed, 1 << uint(i))
		}
	}
	if pressed_on(ed, GRID_TOGGLE) {
		ed.grid = !ed.grid
	}

	sheet_update(ed)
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

	draw_block(ed, CANVAS.x, CANVAS.y, zoom, CANVAS)
	panel(ed, CANVAS)

	if ed.grid {
		for i in 1..<ed.size {
			g := i * rico.SPRITE_SIZE * zoom
			rico.line(mem, CANVAS.x + g, CANVAS.y, CANVAS.x + g, CANVAS.y + CANVAS.h - 1, DIM)
			rico.line(mem, CANVAS.x, CANVAS.y + g, CANVAS.x + CANVAS.w - 1, CANVAS.y + g, DIM)
		}
	}

	if x, y, ok := canvas_cell(ed); ok {
		cx := CANVAS.x + x * zoom
		cy := CANVAS.y + y * zoom
		if zoom != ZOOM || !outline(ed, .Pixel, {cx, cy, zoom, zoom}) {
			rico.rect(mem, cx, cy, cx + zoom - 1, cy + zoom - 1, ACCENT)
		}
	}

	for c in 0..<16 {
		fill_pal(mem, swatch_rect(c), u8(c), p)
	}
	panel(ed, SWATCHES, false)
	if !outline(ed, .Swatch, swatch_rect(int(ed.color))) {
		frame(mem, swatch_rect(int(ed.color)), ACCENT)
	}

	button(ed, PAL_DOWN, "-", false, .Icons, int(Icon.Minus))
	button(ed, PAL_UP, "+", false, .Icons, int(Icon.Plus))
	label := fmt.tprintf("pal %d", p)
	rico.print(mem, label, (PAL_DOWN.x + PAL_DOWN.w + PAL_UP.x) / 2 - rico.text_width(mem, label) / 2, PAL_DOWN.y + 1, TEXT)

	button(ed, PEN, "pen", ed.tool == .Pen, .Icons, int(Icon.Pen))
	button(ed, FILL, "fill", ed.tool == .Fill, .Icons, int(Icon.Fill))
	button(ed, ERASER, "era", ed.tool == .Eraser, .Icons, int(Icon.Eraser))

	for i in 0..<len(SIZE_LABELS) {
		button(ed, size_rect(i), SIZE_LABELS[i], ed.size == 1 << uint(i))
	}
	button(ed, GRID_TOGGLE, "#", ed.grid, .Tools, int(Tool_Icon.Grid))

	draw_block(ed, PREVIEW.x, PREVIEW.y, 1, PREVIEW)
	if 3 * side + 4 <= PREVIEW.w {
		draw_block(ed, PREVIEW.x + side + 4, PREVIEW.y, 2, PREVIEW)
	}

	draw_sheet(ed)
}

@(private)
sprite_status :: proc(ed: ^Editors) -> string {
	side := rico.SPRITE_SIZE * ed.size
	if x, y, ok := canvas_cell(ed); ok {
		return fmt.tprintf("sprite %d  %dx%d  x %d y %d  c %d", ed.sprite, side, side, x, y, ed.color)
	}

	return fmt.tprintf("sprite %d  %dx%d  c %d", ed.sprite, side, side, ed.color)
}