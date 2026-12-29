package rico

import "core:slice"

MAX_TINT :: 16

Blend :: enum u8 {
	Off, Add, Sub, Half,
}

Tint :: struct {
	rgb: u32,
	amount: int,
}

tint :: proc(mem: ^Memory, rgb: u32, amount: int) {
	mem.tint = {snap15(rgb), clamp(amount, 0, MAX_TINT)}
}

@(private)
put :: proc(mem: ^Memory, i: int, px: u8) {
	if mem.blend == .Off {
		mem.screen[i] = px
	} else {
		mem.over[i] = px
	}
	mem.mix[i] = mem.blend
}

@(private)
put_row :: proc(mem: ^Memory, from, to: int, px: u8) {
	if mem.blend == .Off {
		slice.fill(mem.screen[from:to], px)
	} else {
		slice.fill(mem.over[from:to], px)
	}
	slice.fill(mem.mix[from:to], mem.blend)
}

@(private)
pixel_rgb :: proc(mem: ^Memory, pal: ^[16][16]u32, i: int) -> u32 {
	px := mem.screen[i]
	under := pal[px >> 4][px & 15]
	if mem.mix[i] == .Off {
		return under
	}

	px = mem.over[i]
	return mix_rgb(under, pal[px >> 4][px & 15], mem.mix[i])
}

@(private)
mix_rgb :: proc(under, over: u32, mode: Blend) -> u32 {
	c: [3]int
	for &v, ch in c {
		a, b := channel15(under, ch), channel15(over, ch)

		switch mode {
		case .Off:
			v = a
		case .Add:
			v = a + b
		case .Sub:
			v = a - b
		case .Half:
			v = (a + b) / 2
		}
	}
	return rgb15(c[0], c[1], c[2])
}

@(private)
tint_row :: proc(row: []u32, t: Tint) {
	if t.amount == 0 {
		return
	}

	for &px in row {
		c: [3]int
		for &v, ch in c {
			a, b := channel15(px, ch), channel15(t.rgb, ch)
			v = (a * (MAX_TINT - t.amount) + b * t.amount + MAX_TINT / 2) / MAX_TINT
		}
		px = rgb15(c[0], c[1], c[2])
	}
}