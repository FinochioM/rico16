package editors

import "core:fmt"
import "rico16:rico"

Tool :: enum u8 {
	Pen, Fill,
}

ZOOM :: 8
SWATCH :: 12

CANVAS :: Rect{4, 12, rico.SPRITE_SIZE * ZOOM, rico.SPRITE_SIZE * ZOOM}
SWATCHES :: Rect{140, 12, 4 * SWATCH, 4 * SWATCH}
PAL_DOWN :: Rect{194, 12, 10, 8}
PAL_UP :: Rect{242, 12, 10, 8}
PEN :: Rect{194, 24, 27, 8}
FILL :: Rect{225, 24, 27, 8}
PREVIEW_X :: 194
PREVIEW_Y :: 38

NEIGHBOURS := [4][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}

@(private)
swatch_rect :: proc(c: int) -> Rect {
	return {SWATCHES.x + (c % 4) * SWATCH, SWATCHES.y + (c / 4) * SWATCH, SWATCH, SWATCH}
}

@(private)
sprite_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse

	step := 0
	if .Left in k {step -= 1}
	if .Right in k {step += 1}
	if .Up in k {step -= rico.SHEET_COLS}
	if .Down in k {step += rico.SHEET_COLS}

	if step != 0 {
		ed.sprite = clamp(ed.sprite + step, 0, rico.MAX_SPRITES - 1)
		ed.page = ed.sprite / PAGE_SPRITES
	}

	n := ed.sprite
	s := &ed.rom.sprites[n]

	if inside(ed, CANVAS) {
		x := (m.x - CANVAS.x) / ZOOM
		y := (m.y - CANVAS.y) / ZOOM
		i := y * rico.SPRITE_SIZE + x

		if .Right in m.buttons {
			ed.color = s[i]
		} else if .Left in m.buttons {
			switch ed.tool {
			case .Pen:
				s[i] = ed.color
			case .Fill:
				if clicked(ed, .Left) {
					flood_fill(s, x, y, ed.color)
				}
			}
		}
	}

	if .Left in m.buttons && inside(ed, SWATCHES) {
		ed.color = u8((m.y - SWATCHES.y) / SWATCH * 4 + (m.x - SWATCHES.x) / SWATCH)
	}

	p := ed.rom.sprite_pal[n]
	if pressed_on(ed, PAL_DOWN) {
		rico.sprpal(ed.rom, n, p - 1)
	}
	if pressed_on(ed, PAL_UP) {
		rico.sprpal(ed.rom, n, p + 1)
	}

	if pressed_on(ed, PEN) {
		ed.tool = .Pen
	}
	if pressed_on(ed, FILL) {
		ed.tool = .Fill
	}

	sheet_update(ed)
}

@(private)
flood_fill :: proc(s: ^[rico.SPRITE_SIZE * rico.SPRITE_SIZE]u8, x, y: int, c: u8) {
	SIZE :: rico.SPRITE_SIZE

	old := s[y * SIZE + x]
	if old == c {
		return
	}

	stack: [SIZE * SIZE][2]int
	top := 1
	stack[0] = {x, y}
	s[y * SIZE + x] = c

	for top > 0 {
		top -= 1
		at := stack[top]

		for d in NEIGHBOURS {
			nx, ny := at.x + d.x, at.y + d.y
			if nx < 0 || ny < 0 || nx >= SIZE || ny >= SIZE || s[ny * SIZE + nx] != old {
				continue
			}

			s[ny * SIZE + nx] = c
			stack[top] = {nx, ny}
			top += 1
		}
	}
}

@(private)
sprite_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	m := ed.mouse
	n := ed.sprite
	p := ed.rom.sprite_pal[n]
	w, h := rico.screen_size(mem)
	screen := Rect{0, 0, w, h}

	draw_sprite(ed, n, CANVAS.x, CANVAS.y, ZOOM, CANVAS)
	panel(ed, CANVAS)

	if inside(ed, CANVAS) {
		x := CANVAS.x + (m.x - CANVAS.x) / ZOOM * ZOOM
		y := CANVAS.y + (m.y - CANVAS.y) / ZOOM * ZOOM
		if !outline(ed, .Pixel, {x, y, ZOOM, ZOOM}) {
			rico.rect(mem, x, y, x + ZOOM - 1, y + ZOOM - 1, ACCENT)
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

	draw_sprite(ed, n, PREVIEW_X, PREVIEW_Y, 1, screen)
	draw_sprite(ed, n, PREVIEW_X + 20, PREVIEW_Y, 2, screen)

	draw_sheet(ed)
}