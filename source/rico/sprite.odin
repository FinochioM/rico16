package rico

import "core:image/png"
import "core:math"

SPRITE_SIZE :: 16
MAX_SPRITES :: 512
SHEET_COLS :: 16
MAX_BLOCK :: 4

sset :: proc(mem: ^Memory, x, y: int, c: u8) {
	if x < 0 || y < 0 || x >= SHEET_COLS * SPRITE_SIZE || y >= MAX_SPRITES / SHEET_COLS * SPRITE_SIZE {
		return
	}

	n := (y / SPRITE_SIZE) * SHEET_COLS + x / SPRITE_SIZE
	mem.sprites[n][(y % SPRITE_SIZE) * SPRITE_SIZE + x % SPRITE_SIZE] = c & 15
}

sget :: proc(mem: ^Memory, x, y: int) -> u8 {
	if x < 0 || y < 0 || x >= SHEET_COLS * SPRITE_SIZE || y >= MAX_SPRITES / SHEET_COLS * SPRITE_SIZE {
		return 0
	}

	n := (y / SPRITE_SIZE) * SHEET_COLS + x / SPRITE_SIZE
	return mem.sprites[n][(y % SPRITE_SIZE) * SPRITE_SIZE + x % SPRITE_SIZE]
}

sprpal :: proc(mem: ^Memory, n: int, p: u8) {
	if n < 0 || n >= MAX_SPRITES {
		return
	}

	mem.sprite_pal[n] = p & 15
}

@(private)
plot :: proc(mem: ^Memory, x, y: int, c, p: u8) {
	if int(c) in mem.transparent {
		return
	}

	w, _ := screen_size(mem)
	x0, y0, x1, y1 := view(mem)
	if x < x0 || y < y0 || x >= x1 || y >= y1 {
		return
	}

	mem.screen[y * w + x] = p << 4 | mem.draw_pal[c]
}

@(private)
block_texel :: proc(mem: ^Memory, n, px, py: int) -> (c, p: u8, ok: bool) {
	col := n % SHEET_COLS + px / SPRITE_SIZE
	cell := n + py / SPRITE_SIZE * SHEET_COLS + px / SPRITE_SIZE

	if col >= SHEET_COLS || cell >= MAX_SPRITES {
		return
	}

	c = mem.sprites[cell][(py % SPRITE_SIZE) * SPRITE_SIZE + px % SPRITE_SIZE]
	return c, mem.sprite_pal[cell], true
}

spr :: proc(mem: ^Memory, n, x, y: int, flip_x := false, flip_y := false, w := 1, h := 1) {
	if n < 0 || n >= MAX_SPRITES {
		return
	}

	bw := clamp(w, 1, MAX_BLOCK) * SPRITE_SIZE
	bh := clamp(h, 1, MAX_BLOCK) * SPRITE_SIZE
	ox := x - mem.camera.x
	oy := y - mem.camera.y

	for sy in 0..<bh {
		v := bh - 1 - sy if flip_y else sy

		for sx in 0..<bw {
			u := bw - 1 - sx if flip_x else sx

			if c, p, ok := block_texel(mem, n, u, v); ok {
				plot(mem, ox + sx, oy + sy, c, p)
			}
		}
	}
}

sprx :: proc(mem: ^Memory, n: int, cx, cy: f64, angle: f64 = 0, scale_x: f64 = 1, scale_y: f64 = 1, w := 1, h := 1) {
	if n < 0 || n >= MAX_SPRITES || scale_x == 0 || scale_y == 0 {
		return
	}

	bw := f64(clamp(w, 1, MAX_BLOCK) * SPRITE_SIZE)
	bh := f64(clamp(h, 1, MAX_BLOCK) * SPRITE_SIZE)

	ccx := cx - f64(mem.camera.x)
	ccy := cy - f64(mem.camera.y)

	a := angle * math.TAU
	cs, sn := math.cos(a), math.sin(a)

	if abs(cs) < 1e-9 {cs = 0}
	if abs(sn) < 1e-9 {sn = 0}

	r := math.sqrt(bw * bw + bh * bh) / 2 * max(abs(scale_x), abs(scale_y)) + 1

	sw, sh := screen_size(mem)

	x0 := max(int(math.floor(ccx - r)), 0)
	x1 := min(int(math.ceil(ccx + r)), sw - 1)
	y0 := max(int(math.floor(ccy - r)), 0)
	y1 := min(int(math.ceil(ccy + r)), sh - 1)

	for y in y0..=y1 {
		for x in x0..=x1 {
			dx := f64(x) + 0.5 - ccx
			dy := f64(y) + 0.5 - ccy

			u := (dx * cs - dy * sn) / scale_x + bw / 2
			v := (dx * sn + dy * cs) / scale_y + bh / 2

			if u < 0 || v < 0 || u >= bw || v >= bh {
				continue
			}

			if c, p, ok := block_texel(mem, n, int(u), int(v)); ok {
				plot(mem, x, y, c, p)
			}
		}
	}
}

load_sheet :: proc(mem: ^Memory, data: []byte) -> bool {
	img, err := png.load_from_bytes(data, {.alpha_add_if_missing})

	if err != nil {
		return false
	}
	defer png.destroy(img)

	if img.channels != 4 || img.depth != 8 {
		return false
	}

	px := img.pixels[:]

	for n in 0..<MAX_SPRITES {
		ox := (n % SHEET_COLS) * SPRITE_SIZE
		oy := (n / SHEET_COLS) * SPRITE_SIZE
		mem.sprites[n] = {}

		if ox + SPRITE_SIZE > img.width || oy + SPRITE_SIZE > img.height {
			continue
		}

		for y in 0..<SPRITE_SIZE {
			for x in 0..<SPRITE_SIZE {
				i := ((oy + y) * img.width + ox + x) * 4
				if px[i + 3] < 128 {
					continue
				}

				rgb := u32(px[i]) << 16 | u32(px[i + 1]) << 8 | u32(px[i + 2])
				mem.sprites[n][y * SPRITE_SIZE + x] = nearest_color(mem, rgb)
			}
		}
	}

	return true
}

load_palettes :: proc(mem: ^Memory, data: []byte) -> bool {
	img, err := png.load_from_bytes(data, {.alpha_add_if_missing})
	if err != nil {
		return false
	}
	defer png.destroy(img)

	if img.channels != 4 || img.depth != 8 || img.width < 16 {
		return false
	}

	px := img.pixels[:]

	for p in 0..<min(img.height, 16) {
		for c in 0..<16 {
			i := (p*img.width + c) * 4
			mem.palettes[p][c] = snap15(u32(px[i]) << 16 | u32(px[i + 1]) << 8 | u32(px[i + 2]))
		}
	}

	return true
}

fget :: proc(mem: ^Memory, n: int) -> u8 {
	if n < 0 || n >= MAX_SPRITES {
		return 0
	}

	return mem.sprite_flags[n]
}

fset :: proc(mem: ^Memory, n: int, f: u8) {
	if n < 0 || n >= MAX_SPRITES {
		return
	}

	mem.sprite_flags[n] = f
}