package editors

import "rico16:rico"

MAP_VIEW :: Rect{0, 20, 256, 120}

layer_rect :: proc(l: int) -> Rect {
	return {30 + l * 12, 10, 11, 9}
}

LAYER_LABELS := [rico.MAP_LAYERS]string{"0", "1", "2", "3"}

@(private)
map_cell :: proc(ed: ^Editors) -> (cx, cy: int, ok: bool) {
	if !inside(ed, MAP_VIEW) {
		return
	}

	cx = (ed.mouse.x - MAP_VIEW.x + ed.map_x) / rico.SPRITE_SIZE
	cy = (ed.mouse.y - MAP_VIEW.y + ed.map_y) / rico.SPRITE_SIZE

	lay := &ed.rom.maps[ed.layer]
	return cx, cy, cx < lay.w && cy < lay.h
}

@(private)
map_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse
	u := &ed.map_undo
	art_keys(ed, u, input)
	if clicked(ed, .Left) {
		art_begin(u)
	}

	if .Left in k {ed.map_x -= rico.SPRITE_SIZE}
	if .Right in k {ed.map_x += rico.SPRITE_SIZE}
	if .Up in k {ed.map_y -= rico.SPRITE_SIZE}
	if .Down in k {ed.map_y += rico.SPRITE_SIZE}

	if .Middle in m.buttons {
		ed.map_x -= m.x - ed.prev_x
		ed.map_y -= m.y - ed.prev_y
	}

	lay := &ed.rom.maps[ed.layer]
	ed.map_x = clamp(ed.map_x, 0, max(lay.w * rico.SPRITE_SIZE - MAP_VIEW.w, 0))
	ed.map_y = clamp(ed.map_y, 0, max(lay.h * rico.SPRITE_SIZE - MAP_VIEW.h, 0))

	if cx, cy, ok := map_cell(ed); ok {
		if .Right in m.buttons {
			ed.sprite = rico.mget(ed.rom, ed.layer, cx, cy)
			ed.size = 1
			ed.page = ed.sprite / PAGE_SPRITES
		} else if .Left in m.buttons {
			for j in 0..<ed.size {
				for i in 0..<ed.size {
					if cx + i < lay.w && cy + j < lay.h {
						art_set(ed, u, .Tile, ed.layer, (cy + j) * rico.MAP_SIZE + cx + i, ed.sprite + j * rico.SHEET_COLS + i)
					}
				}
			}
		}
	}

	for l in 0..<rico.MAP_LAYERS {
		if pressed_on(ed, layer_rect(l)) {
			ed.layer = l
		}
	}

	sheet_update(ed)
}

@(private)
map_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	S :: rico.SPRITE_SIZE
	lay := &ed.rom.maps[ed.layer]

	ax := MAP_VIEW.x - ed.map_x
	ay := MAP_VIEW.y - ed.map_y
	rico.rectfill(mem, MAP_VIEW.x, MAP_VIEW.y, MAP_VIEW.x + MAP_VIEW.w - 1, MAP_VIEW.y + MAP_VIEW.h - 1, BG)
	rico.rectfill(mem,
		max(ax, MAP_VIEW.x), max(ay, MAP_VIEW.y),
		min(ax + lay.w * S, MAP_VIEW.x + MAP_VIEW.w) - 1, min(ay + lay.h * S, MAP_VIEW.y + MAP_VIEW.h) - 1, 0)

	for l in 0..=ed.layer {
		ml := &ed.rom.maps[l]
		x0 := ed.map_x / S
		y0 := ed.map_y / S

		for cy in y0..=y0 + MAP_VIEW.h / S + 1 {
			for cx in x0..=x0 + MAP_VIEW.w / S + 1 {
				if cx >= ml.w || cy >= ml.h {
					continue
				}

				n := int(ml.tiles[cy * rico.MAP_SIZE + cx])
				if n != 0 {
					draw_sprite(ed, n, MAP_VIEW.x + cx * S - ed.map_x, MAP_VIEW.y + cy * S - ed.map_y, 1, MAP_VIEW, false)
				}
			}
		}
	}

	if cx, cy, ok := map_cell(ed); ok {
		x := MAP_VIEW.x + cx * S - ed.map_x
		y := MAP_VIEW.y + cy * S - ed.map_y
		side := S * ed.size
		visible := y >= MAP_VIEW.y && y + S <= MAP_VIEW.y + MAP_VIEW.h
		if ed.size > 1 || !visible || !outline(ed, .Select, {x, y, S, S}) {
			clip_frame(mem, {x + 1, y + 1, side - 2, side - 2}, MAP_VIEW, ACCENT)
		}
	}

	if !has(ed, .Layout_Map) {
		rico.print(mem, "layer", 4, 11, TEXT)
	}
	for l in 0..<rico.MAP_LAYERS {
		button(ed, layer_rect(l), LAYER_LABELS[l], l == ed.layer)
	}

	draw_sheet(ed)
}