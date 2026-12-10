package main

import "rico16:rico"

BOOT_NOISE :: 60
BOOT_BANNER :: 70
BANNER_DONE :: 1000

NOISE := [?][4]u8 {
	{0, 0, 0, 0},
	{1, 0, 1, 0},
	{10, 11, 10, 0},
	{11, 14, 6, 9},
	{8, 9, 8, 7},
	{0, 0, 0, 0},
}

RAMP := [?]u8 {0, 1, 2, 10, 11, 12, 14, 15, 9, 8, 6, 3, 4, 5}

BOOT_LINES := [?]string {
	"",
	TITLE,
	"16-bit fantasy console",
	"rico16.com",
}


Boot :: struct {
	ticks: int,
}

boot_tick :: proc(b: ^Boot, loaded: f32) -> bool {
	if b.ticks < BOOT_NOISE || loaded >= 1 {
		b.ticks += 1
	}

	return b.ticks >= BOOT_NOISE + BOOT_BANNER
}

boot_noise :: proc(b: ^Boot, mem: ^rico.Memory) {
	w, h := rico.screen_size(mem)
	stripe := NOISE[b.ticks * len(NOISE) / BOOT_NOISE]

	for j in 0..<rico.SPRITE_SIZE {
		for i in 0..<rico.SPRITE_SIZE {
			mem.sprites[0][j * rico.SPRITE_SIZE + i] = stripe[(i / 4 + j / 4) % 4]
		}
	}

	for y := 0; y < h; y += rico.SPRITE_SIZE {
		for x := 0; x < w; x += rico.SPRITE_SIZE {
			rico.spr(mem, 0, x, y)
		}
	}
}

boot_banner :: proc(mem: ^rico.Memory, top, t: int) {
	y := top

	for line, row in BOOT_LINES {
		x := 2
		for ch, col in line {
			d := t - (col + row * 3)
			if d < 0 {
				break
			}
			k := min((col + row * 2) / 2 + 3, len(RAMP) - 1)
			c := 5 if d < 3 else RAMP[k]
			x = rico.print(mem, string([]u8{u8(ch)}), x, y, c)
		}
		y += rico.LINE_HEIGHT
	}
}

boot_draw :: proc(b: ^Boot, mem: ^rico.Memory) {
	rico.cls(mem, 0)

	if b.ticks < BOOT_NOISE {
		boot_noise(b, mem)
	} else {
		boot_banner(mem, 2, b.ticks - BOOT_NOISE)
	}
}