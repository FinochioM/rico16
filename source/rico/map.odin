package rico

MAP_LAYERS :: 4
MAP_SIZE :: 128

TILE_SPRITE :: 0x1ff
TILE_FLIP_X :: 0x200
TILE_FLIP_Y :: 0x400
TILE_OWN_PAL :: 0x800
TILE_PAL_SHIFT :: 12

Map_Layer :: struct {
	w, h: int,
	tiles: [MAP_SIZE * MAP_SIZE]u16,
}

reset_maps :: proc(mem: ^Memory) {
	for &m in mem.maps {
		m.w, m.h = MAP_SIZE, MAP_SIZE
		m.tiles = {}
	}
}

map_size :: proc(mem: ^Memory, layer, w, h:int) {
	if layer < 0 || layer >= MAP_LAYERS {
		return
	}

	mem.maps[layer].w = clamp(w, 1, MAP_SIZE)
	mem.maps[layer].h = clamp(h, 1, MAP_SIZE)
}

mset :: proc(mem: ^Memory, layer, cx, cy, n:int, flip_x := false, flip_y := false, pal := -1) {
	if layer < 0 || layer >= MAP_LAYERS || n < 0 || n >= MAX_SPRITES {
		return
	}

	m := &mem.maps[layer]
	if cx < 0 || cy < 0 || cx >= m.w || cy >= m.h {
		return
	}

	m.tiles[cy * MAP_SIZE + cx] = make_tile(n, flip_x, flip_y, pal)
}

make_tile :: proc(n: int, flip_x, flip_y: bool, pal: int) -> u16 {
	if n == 0 {
		return 0
	}

	t := u16(n & TILE_SPRITE)
	if flip_x {
		t |= TILE_FLIP_X
	}
	if flip_y {
		t |= TILE_FLIP_Y
	}
	if pal >= 0 {
		t |= TILE_OWN_PAL | u16(pal & 15) << TILE_PAL_SHIFT
	}
	return t
}

tile_pal :: proc(mem: ^Memory, t: u16) -> u8 {
	if t & TILE_OWN_PAL != 0 {
		return u8(t >> TILE_PAL_SHIFT)
	}
	return mem.sprite_pal[t & TILE_SPRITE]
}

get_tile :: proc(mem: ^Memory, layer, cx, cy: int) -> u16 {
	if layer < 0 || layer >= MAP_LAYERS {
		return 0
	}

	m := &mem.maps[layer]
	if cx < 0 || cy < 0 || cx >= m.w || cy >= m.h {
		return 0
	}

	return m.tiles[cy * MAP_SIZE + cx]
}

mget :: proc(mem: ^Memory, layer, cx, cy: int) -> int {
	return int(get_tile(mem, layer, cx, cy) & TILE_SPRITE)
}

@(private)
map_texel :: proc(mem: ^Memory, m: ^Map_Layer, wx, wy: int, only: u8 = 0) -> (c, p: u8, ok: bool) {
	px := wx %% (m.w * SPRITE_SIZE)
	py := wy %% (m.h * SPRITE_SIZE)

	t := m.tiles[(py / SPRITE_SIZE) * MAP_SIZE + px / SPRITE_SIZE]
	n := t & TILE_SPRITE
	if n == 0 || (only != 0 && mem.sprite_flags[n] & only == 0) {
		return
	}

	u, v := px % SPRITE_SIZE, py % SPRITE_SIZE
	if t & TILE_FLIP_X != 0 {
		u = SPRITE_SIZE - 1 - u
	}
	if t & TILE_FLIP_Y != 0 {
		v = SPRITE_SIZE - 1 - v
	}

	return mem.sprites[n][v * SPRITE_SIZE + u], tile_pal(mem, t), true
}

draw_map :: proc(mem: ^Memory, layer, x, y: int, only: u8 = 0) {
	if layer < 0 || layer >= MAP_LAYERS {
		return
	}

	m := &mem.maps[layer]
	w, h := screen_size(mem)

	ox := x - mem.camera.x
	oy := y - mem.camera.y

	for sy in 0..<h {
		for sx in 0..<w {
			if c, p, ok := map_texel(mem, m, sx - ox, sy - oy, only); ok {
				plot(mem, sx, sy, c, p)
			}
		}
	}
}
