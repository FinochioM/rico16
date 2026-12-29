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

MAP_FLIP_H :: Rect{126, 13, 11, 12}
MAP_FLIP_V :: Rect{138, 13, 11, 12}
MAP_PAL_DOWN :: Rect{154, 13, 11, 12}
MAP_PAL_VALUE :: Rect{166, 13, 28, 12}
MAP_PAL_UP :: Rect{195, 13, 11, 12}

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
		case 'h':
			ed.tile_flip_x = !ed.tile_flip_x
		case 'v':
			ed.tile_flip_y = !ed.tile_flip_y
		case '[':
			tile_pal_step(ed, -1)
		case ']':
			tile_pal_step(ed, 1)
		case '0':
			tile_look(ed, 0)
		}
	}

	map_clamp(ed)

	if cx, cy, ok := map_cell(ed); ok {
		if .Right in m.buttons {
			ed.sprite = rico.mget(ed.rom, ed.layer, cx, cy)
			tile_look(ed, rico.get_tile(ed.rom, ed.layer, cx, cy))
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

	if pressed_on(ed, MAP_FLIP_H) {
		ed.tile_flip_x = !ed.tile_flip_x
	}
	if pressed_on(ed, MAP_FLIP_V) {
		ed.tile_flip_y = !ed.tile_flip_y
	}
	if pressed_on(ed, MAP_PAL_DOWN) {
		tile_pal_step(ed, -1)
	}
	if pressed_on(ed, MAP_PAL_UP) {
		tile_pal_step(ed, 1)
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

			tile := 0 if erase else int(brush_tile(ed, i, j))
			art_set(ed, u, .Tile, ed.layer, (cy + j) * rico.MAP_SIZE + cx + i, tile)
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
		art_set(ed, u, .Tile, ed.layer, at.y * rico.MAP_SIZE + at.x, int(brush_tile(ed, i, j)))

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
draw_tile :: proc(ed: ^Editors, tile: u16, x, y, scale: int, clip: Rect) {
	S :: rico.SPRITE_SIZE
	s := &ed.rom.sprites[tile & rico.TILE_SPRITE]
	p := rico.tile_pal(ed.rom, tile)

	for ty in 0..<S / scale {
		for tx in 0..<S / scale {
			u, v := tx * scale, ty * scale
			if tile & rico.TILE_FLIP_X != 0 {
				u = S - 1 - u
			}
			if tile & rico.TILE_FLIP_Y != 0 {
				v = S - 1 - v
			}

			c := s[v * S + u]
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
	separator(ed, MAP_FLIP_H.x - 3)
	separator(ed, MAP_PAL_DOWN.x - 3)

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

				tile := ml.tiles[cy * rico.MAP_SIZE + cx]
				if tile != 0 {
					draw_tile(ed, tile, ax + cx * t, ay + cy * t, s, MAP_VIEW)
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
		if ed.map_tool == .Pen {
			for j in 0..<ed.size {
				for i in 0..<ed.size {
					draw_tile(ed, brush_tile(ed, i, j), x + i * t, y + j * t, s, MAP_VIEW)
				}
			}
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

	icon_button(ed, MAP_FLIP_H, "h", ed.tile_flip_x, int(Icon.Flip_H), true)
	icon_button(ed, MAP_FLIP_V, "v", ed.tile_flip_y, int(Icon.Flip_V), true)

	icon_button(ed, MAP_PAL_DOWN, "-", false, int(Icon.Minus), true)
	icon_button(ed, MAP_PAL_UP, "+", false, int(Icon.Plus), true)
	label := fmt.tprintf("pal %d", ed.tile_pal - 1) if ed.tile_pal > 0 else "pal -"
	rico.print(mem, label, MAP_PAL_VALUE.x + (MAP_PAL_VALUE.w - rico.text_width(mem, label)) / 2, MAP_PAL_VALUE.y + 3, TEXT)

	draw_sheet(ed)
}

@(private)
map_status :: proc(ed: ^Editors) -> string {
	if cx, cy, ok := map_cell(ed); ok {
		return fmt.tprintf("x %d y %d  tile %d  layer %d", cx, cy, rico.mget(ed.rom, ed.layer, cx, cy), ed.layer)
	}

	return fmt.tprintf("tile %d  layer %d", ed.sprite, ed.layer)
}

@(private)
tile_look :: proc(ed: ^Editors, t: u16) {
	ed.tile_flip_x = t & rico.TILE_FLIP_X != 0
	ed.tile_flip_y = t & rico.TILE_FLIP_Y != 0
	ed.tile_pal = 0
	if t & rico.TILE_OWN_PAL != 0 {
		ed.tile_pal = int(t >> rico.TILE_PAL_SHIFT) + 1
	}
}

@(private)
tile_pal_step :: proc(ed: ^Editors, d: int) {
	ed.tile_pal = (ed.tile_pal + d) %% 17
}

@(private)
brush_tile :: proc(ed: ^Editors, i, j: int) -> u16 {
	u := ed.size - 1 - i if ed.tile_flip_x else i
	v := ed.size - 1 - j if ed.tile_flip_y else j
	n := ed.sprite + v * rico.SHEET_COLS + u
	return rico.make_tile(n, ed.tile_flip_x, ed.tile_flip_y, ed.tile_pal - 1)
}