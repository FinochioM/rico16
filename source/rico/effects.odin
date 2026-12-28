package rico

MAX_MOSAIC :: 16

Scan :: struct {
	on: bool,
	shift: [SCREEN_MAX_H]int,
	line: [SCREEN_MAX_H]int,
	palettes: [SCREEN_MAX_H][16][16]u32,
}

mosaic :: proc(mem: ^Memory, n: int) {
	mem.mosaic = clamp(n, 1, MAX_MOSAIC)
}

effects_off :: proc(mem: ^Memory) {
	mem.scan.on = false
	mem.mosaic = 1
}

@(private)
scan_to_rgb :: proc(mem: ^Memory, out: []u32) {
	w, h := screen_size(mem)

	for y in 0..<h {
		pal := &mem.scan.palettes[y]
		from := mem.scan.line[y]

		for x in 0..<w {
			px: u8
			if from >= 0 && from < h {
				px = mem.screen[from * w + (x - mem.scan.shift[y]) %% w]
			}
			out[y * w + x] = pal[px >> 4][px & 15]
		}
	}
}

@(private)
mosaic_rgb :: proc(mem: ^Memory, out: []u32) {
	w, h := screen_size(mem)
	n := mem.mosaic

	for y in 0..<h {
		for x in 0..<w {
			out[y * w + x] = out[(y - y % n) * w + x - x % n]
		}
	}
}