package cart

Gif :: struct {
	w, h, scale: int,
	frames: int,
	ticks: int,
	pal: [256]u32,
	colors: int,
	native: []u8,
	px: []u8,
	body: [dynamic]byte,
}

@(private)
Bits :: struct {
	out: ^[dynamic]byte,
	acc: u32,
	n: uint,
	block: [255]byte,
	used: int,
}

gif_start :: proc(g: ^Gif, w, h, scale: int) {
	gif_destroy(g)
	g.w, g.h, g.scale = w, h, scale
	g.native = make([]u8, w * h)
	g.px = make([]u8, w * scale * h * scale)
	g.body = make([dynamic]byte)
}

gif_destroy :: proc(g: ^Gif) {
	delete(g.native)
	delete(g.px)
	delete(g.body)
	g^ = {}
}

gif_frame :: proc(g: ^Gif, rgb: []u32) {
	last := rgb[0] + 1
	idx := u8(0)

	for c, i in rgb[:g.w * g.h] {
		if c != last {
			idx = color_index(g, c)
			last = c
		}
		g.native[i] = idx
	}

	sw, sh := g.w * g.scale, g.h * g.scale
	for y in 0..<sh {
		for x in 0..<sw {
			g.px[y * sw + x] = g.native[(y / g.scale) * g.w + x / g.scale]
		}
	}

	delay := u8(4) if g.frames % 3 == 2 else u8(3)
	append(&g.body, 0x21, 0xf9, 4, 0, delay, 0, 0, 0)
	append(&g.body, 0x2c, 0, 0, 0, 0, u8(sw), u8(sw >> 8), u8(sh), u8(sh >> 8), 0)
	lzw(&g.body, g.px)

	g.frames += 1
}

gif_finish :: proc(g: ^Gif, allocator := context.allocator) -> []byte {
	sw, sh := g.w * g.scale, g.h * g.scale

	out := make([dynamic]byte, 0, len(g.body) + 1024, allocator)
	append(&out, "GIF89a")
	append(&out, u8(sw), u8(sw >> 8), u8(sh), u8(sh >> 8), 0xf7, 0, 0)

	for c in g.pal {
		append(&out, u8(c >> 16), u8(c >> 8), u8(c))
	}

	append(&out, 0x21, 0xff, 11)
	append(&out, "NETSCAPE2.0")
	append(&out, 3, 1, 0, 0, 0)

	append(&out, ..g.body[:])
	append(&out, 0x3b)

	return out[:]
}

@(private)
color_index :: proc(g: ^Gif, c: u32) -> u8 {
	for i in 0..<g.colors {
		if g.pal[i] == c {
			return u8(i)
		}
	}

	if g.colors == len(g.pal) {
		return 0
	}

	g.pal[g.colors] = c
	g.colors += 1
	return u8(g.colors - 1)
}

@(private)
lzw :: proc(out: ^[dynamic]byte, px: []u8) {
	CLEAR :: 256
	END :: 257

	append(out, 8)

	table := make(map[u32]u16, 4096, context.temp_allocator)
	b := Bits{out = out}
	size := 9
	next := 258

	put_code(&b, CLEAR, size)

	prefix := int(px[0])
	for k in px[1:] {
		key := u32(prefix) << 8 | u32(k)
		if code, ok := table[key]; ok {
			prefix = int(code)
			continue
		}

		put_code(&b, prefix, size)

		if next < 4096 {
			table[key] = u16(next)
			next += 1
			if next > 1 << uint(size) && size < 12 {
				size += 1
			}
		} else {
			put_code(&b, CLEAR, size)
			clear_map(&table)
			size = 9
			next = 258
		}

		prefix = int(k)
	}

	put_code(&b, prefix, size)
	put_code(&b, END, size)

	if b.n > 0 {
		put_byte(&b, u8(b.acc))
	}
	flush_block(&b)
	append(out, 0)
}

@(private)
put_code :: proc(b: ^Bits, code, size: int) {
	b.acc |= u32(code) << b.n
	b.n += uint(size)

	for b.n >= 8 {
		put_byte(b, u8(b.acc))
		b.acc >>= 8
		b.n -= 8
	}
}

@(private)
put_byte :: proc(b: ^Bits, v: u8) {
	b.block[b.used] = v
	b.used += 1

	if b.used == len(b.block) {
		flush_block(b)
	}
}

@(private)
flush_block :: proc(b: ^Bits) {
	if b.used == 0 {
		return
	}

	append(b.out, u8(b.used))
	append(b.out, ..b.block[:b.used])
	b.used = 0
}