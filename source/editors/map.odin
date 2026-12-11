package editors

import "core:fmt"
import "rico16:rico"

MAP_VIEW :: Rect{0, 27, 256, 112}
MAX_MAP_ZOOM :: 2

MAP_PEN :: Rect{2, 13, 11, 12}
MAP_FILL :: Rect{14, 13, 11, 12}
MAP_ERASER :: Rect{26, 13, 11, 12}
MAP_SOLO :: Rect{94, 13, 11, 12}
MAP_GRID :: Rect{110, 13, 11, 12}

LAYER_LABELS := [rico.MAP_LAYERS]string{"0", "1", "2", "3"}

layer_rect :: proc(l: int) -> Rect {
	return {42 + l * 12, 13, 11, 12}
}

@(private)
map_scale :: proc(ed: ^Editors) -> int {
	return 1 << uint(ed.map_zoom)
}

@(private)
map_cell :: proc(ed: ^Editors) -> (cx, cy: int, ok: bool) {
	if !inside(ed, MAP_VIEW) {
		return
	}

	s := map_scale(ed)
	cx = ((ed.mouse.x - MAP_VIEW.x) * s + ed.map_x) / rico.SPRITE_SIZE
	cy = ((ed.mouse.y - MAP_VIEW.y) * s + ed.map_y) / rico.SPRITE_SIZE

	lay := &ed.rom.maps[ed.layer]
	return cx, cy, cx < lay.w && cy < lay.h
}

@(private)
map_clamp :: proc(ed: ^Editors) {
	s := map_scale(ed)
	lay := &ed.rom.maps[ed.layer]
	ed.map_x = clamp(ed.map_x, 0, max(lay.w * rico.SPRITE_SIZE - MAP_VIEW.w * s, 0)) / s * s
	ed.map_y = clamp(ed.map_y, 0, max(lay.h * rico.SPRITE_SIZE - MAP_VIEW.h * s, 0)) / s * s
}

@(private)
map_set_zoom :: proc(ed: ^Editors, zoom: int) {
	old := map_scale(ed)
	ed.map_zoom = clamp(zoom, 0, MAX_MAP_ZOOM)
	s := map_scale(ed)

	mx := ed.mouse.x - MAP_VIEW.x
	my := ed.mouse.y - MAP_VIEW.y
	ed.map_x = ed.map_x + mx * old - mx * s
	ed.map_y = ed.map_y + my * old - my * s
	map_clamp(ed)
}

@(private)
map_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse
	u := &ed.map_undo
	s := map_scale(ed)
	art_keys(ed, u, input)
	if clicked(ed, .Left) {
		art_begin(u)
	}

	if .Left in k {ed.map_x -= rico.SPRITE_SIZE * s}
	if .Right in k {ed.map_x += rico.SPRITE_SIZE * s}
	if .Up in k {ed.map_y -= rico.SPRITE_SIZE * s}
	if .Down in k {ed.map_y += rico.SPRITE_SIZE * s}

	if .Middle in m.buttons {
		ed.map_x -= (m.x - ed.prev_x) * s
		ed.map_y -= (m.y - ed.prev_y) * s
	}

	if m.wheel > 0 && inside(ed, MAP_VIEW) {
		map_set_zoom(ed, ed.map_zoom - 1)
	}
	if m.wheel < 0 && inside(ed, MAP_VIEW) {
		map_set_zoom(ed, ed.map_zoom + 1)
	}

	for ch in input.typed {
		switch ch {
		case '1':
			ed.map_tool = .Pen
		case '2':
			ed.map_tool = .Fill
		case '3':
			ed.map_tool = .Eraser
		case 'g':
			ed.map_grid = !ed.map_grid
		case 's':
			ed.map_solo = !ed.map_solo
		}
	}

	map_clamp(ed)

	if cx, cy, ok := map_cell(ed); ok {
		if .Right in m.buttons {
			ed.sprite = rico.mget(ed.rom, ed.layer, cx, cy)
			ed.size = 1
			sheet_show(ed)
		} else if .Left in m.buttons {
			switch ed.map_tool {
			case .Pen:
				map_stamp(ed, u, cx, cy, false)
			case .Eraser:
				map_stamp(ed, u, cx, cy, true)
			case .Fill:
				if clicked(ed, .Left) {
					map_fill(ed, u, cx, cy)
				}
			case .Select:
			}
		}
	}

	for l in 0..<rico.MAP_LAYERS {
		if pressed_on(ed, layer_rect(l)) {
			ed.layer = l
		}
	}

	if pressed_on(ed, MAP_PEN) {
		ed.map_tool = .Pen
	}
	if pressed_on(ed, MAP_FILL) {
		ed.map_tool = .Fill
	}
	if pressed_on(ed, MAP_ERASER) {
		ed.map_tool = .Eraser
	}
	if pressed_on(ed, MAP_SOLO) {
		ed.map_solo = !ed.map_solo
	}
	if pressed_on(ed, MAP_GRID) {
		ed.map_grid = !ed.map_grid
	}

	sheet_update(ed)
}

@(private)
map_stamp :: proc(ed: ^Editors, u: ^Art_Undo, cx, cy: int, erase: bool) {
	lay := &ed.rom.maps[ed.layer]

	for j in 0..<ed.size {
		for i in 0..<ed.size {
			if cx + i >= lay.w || cy + j >= lay.h {
				continue
			}

			n := ed.sprite + j * rico.SHEET_COLS + i
			if erase {
				n = 0
			}
			art_set(ed, u, .Tile, ed.layer, (cy + j) * rico.MAP_SIZE + cx + i, n)
		}
	}
}

@(private)
map_fill :: proc(ed: ^Editors, u: ^Art_Undo, x, y: int) {
	lay := &ed.rom.maps[ed.layer]
	old := lay.tiles[y * rico.MAP_SIZE + x]

	seen := make([]bool, rico.MAP_SIZE * rico.MAP_SIZE, context.temp_allocator)
	stack := make([dynamic][2]int, context.temp_allocator)
	append(&stack, [2]int{x, y})
	seen[y * rico.MAP_SIZE + x] = true

	for len(stack) > 0 {
		at := pop(&stack)
		i := (at.x - x) %% ed.size
		j := (at.y - y) %% ed.size
		art_set(ed, u, .Tile, ed.layer, at.y * rico.MAP_SIZE + at.x, ed.sprite + j * rico.SHEET_COLS + i)

		for d in NEIGHBOURS {
			nx, ny := at.x + d.x, at.y + d.y
			if nx < 0 || ny < 0 || nx >= lay.w || ny >= lay.h {
				continue
			}

			c := ny * rico.MAP_SIZE + nx
			if seen[c] || lay.tiles[c] != old {
				continue
			}

			seen[c] = true
			append(&stack, [2]int{nx, ny})
		}
	}
}

@(private)
draw_tile :: proc(ed: ^Editors, n, x, y, scale: int, clip: Rect) {
	S :: rico.SPRITE_SIZE
	s := &ed.rom.sprites[n]
	p := ed.rom.sprite_pal[n]

	for ty in 0..<S / scale {
		for tx in 0..<S / scale {
			c := s[ty * scale * S + tx * scale]
			if c != 0 {
				cpx(ed, x + tx, y + ty, c, p, clip)
			}
		}
	}
}

@(private)
map_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	S :: rico.SPRITE_SIZE
	s := map_scale(ed)
	t := S / s
	lay := &ed.rom.maps[ed.layer]

	inset(ed, OPTIONS)
	separator(ed, layer_rect(0).x - 3)
	separator(ed, MAP_SOLO.x - 3)
	separator(ed, MAP_GRID.x - 3)

	ax := MAP_VIEW.x - ed.map_x / s
	ay := MAP_VIEW.y - ed.map_y / s
	rico.rectfill(mem, MAP_VIEW.x, MAP_VIEW.y, MAP_VIEW.x + MAP_VIEW.w - 1, MAP_VIEW.y + MAP_VIEW.h - 1, BG)
	rico.rectfill(mem,
		max(ax, MAP_VIEW.x), max(ay, MAP_VIEW.y),
		min(ax + lay.w * t, MAP_VIEW.x + MAP_VIEW.w) - 1, min(ay + lay.h * t, MAP_VIEW.y + MAP_VIEW.h) - 1, 0)

	x0 := ed.map_x / S
	y0 := ed.map_y / S
	cols := MAP_VIEW.w / t + 1
	rows := MAP_VIEW.h / t + 1

	for l in 0..<rico.MAP_LAYERS {
		if ed.map_solo && l != ed.layer {
			continue
		}

		ml := &ed.rom.maps[l]
		for cy in y0..=y0 + rows {
			for cx in x0..=x0 + cols {
				if cx >= ml.w || cy >= ml.h {
					continue
				}

				n := int(ml.tiles[cy * rico.MAP_SIZE + cx])
				if n != 0 {
					draw_tile(ed, n, ax + cx * t, ay + cy * t, s, MAP_VIEW)
				}
			}
		}
	}

	if ed.map_grid {
		for cy in y0..=y0 + rows {
			for cx in x0..=x0 + cols {
				if cx <= lay.w && cy <= lay.h {
					px(mem, ax + cx * t, ay + cy * t, DIM, 0, MAP_VIEW)
				}
			}
		}
	}

	if cx, cy, ok := map_cell(ed); ok {
		x := ax + cx * t
		y := ay + cy * t
		side := t * ed.size
		if ed.map_tool == .Fill {
			side = t
		}
		clip_frame(mem, {x + 1, y + 1, side - 2, side - 2}, MAP_VIEW, ACCENT)
	}

	icon_button(ed, MAP_PEN, "p", ed.map_tool == .Pen, int(Icon.Pen))
	icon_button(ed, MAP_FILL, "f", ed.map_tool == .Fill, int(Icon.Fill))
	icon_button(ed, MAP_ERASER, "e", ed.map_tool == .Eraser, int(Icon.Eraser))
	for l in 0..<rico.MAP_LAYERS {
		icon_button(ed, layer_rect(l), LAYER_LABELS[l], l == ed.layer, int(Icon.Layer_0) + l)
	}
	icon_button(ed, MAP_SOLO, "s", ed.map_solo, int(Icon.Solo))
	icon_button(ed, MAP_GRID, "#", ed.map_grid, int(Icon.Grid))

	draw_sheet(ed)
}

@(private)
map_status :: proc(ed: ^Editors) -> string {
	if cx, cy, ok := map_cell(ed); ok {
		return fmt.tprintf("x %d y %d  tile %d  layer %d", cx, cy, rico.mget(ed.rom, ed.layer, cx, cy), ed.layer)
	}

	return fmt.tprintf("tile %d  layer %d", ed.sprite, ed.layer)
}