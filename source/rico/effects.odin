package rico

MAX_MOSAIC :: 16

Scan :: struct {
	on: bool,
	shift: [SCREEN_MAX_H]int,
	line: [SCREEN_MAX_H]int,
	palettes: [SCREEN_MAX_H][16][16]u32,
	tints: [SCREEN_MAX_H]Tint,
}

mosaic :: proc(mem: ^Memory, n: int) {
	mem.mosaic = clamp(n, 1, MAX_MOSAIC)
}

effects_off :: proc(mem: ^Memory) {
	mem.scan.on = false
	mem.mosaic = 1
	mem.tint = {}
}

@(private)
scan_to_rgb :: proc(mem: ^Memory, out: []u32) {
	w, h := screen_size(mem)

	for y in 0..<h {
		pal := &mem.scan.palettes[y]
		from := mem.scan.line[y]

		for x in 0..<w {
			out[y * w + x] = pal[0][0]
			if from >= 0 && from < h {
				out[y * w + x] = pixel_rgb(mem, pal, from * w + (x - mem.scan.shift[y]) %% w)
			}
		}
		tint_row(out[y * w:(y + 1) * w], mem.scan.tints[y])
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