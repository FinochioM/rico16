package cart

import "core:hash"
import "core:image/png"
import "rico16:rico"

LABEL_W :: 256
LABEL_H :: 256
LABEL_SCALE :: 2
PNG_W :: LABEL_W * LABEL_SCALE
PNG_H :: LABEL_H * LABEL_SCALE
CAPACITY :: 64 * 1024
MAGIC :: "R16\x02"
MAGIC_V1 :: "R16\x01"
PAYLOAD_HEADER :: 12
SOUND_HEADER :: 8

Png_Error :: enum {
	None,
	Too_Big,
	Not_A_Png,
	Not_A_Cart,
}

write_png :: proc(mem: ^rico.Memory, code: string, label: []u32, allocator := context.allocator) -> (data: []byte, used: int, err: Png_Error) {
	text := write(mem, code, context.temp_allocator, false)
	packed := compress(transmute([]byte)text, context.temp_allocator)

	used = PAYLOAD_HEADER + len(packed)
	if used > CAPACITY {
		return nil, used, .Too_Big
	}

	ram := mem.sound_ram[:rico.sound_used(mem)]
	sound := compress(ram, context.temp_allocator)

	payload := make([dynamic]byte, 0, used + SOUND_HEADER + len(sound), context.temp_allocator)
	append(&payload, MAGIC)
	put_u32(&payload, u32(len(text)), false)
	put_u32(&payload, u32(len(packed)), false)
	append(&payload, ..packed)
	put_u32(&payload, u32(len(ram)), false)
	put_u32(&payload, u32(len(sound)), false)
	append(&payload, ..sound)

	pixels := make([]byte, PNG_W * PNG_H * 4, context.temp_allocator)
	for i in 0..<PNG_W * PNG_H {
		x := i % PNG_W / LABEL_SCALE
		y := i / PNG_W / LABEL_SCALE
		at := y * LABEL_W + x
		rgb := label[at] if at < len(label) else 0
		b := payload[i] if i < len(payload) else 0

		p := pixels[i * 4:]
		p[0] = u8(rgb >> 16) & 0xfc | b >> 6 & 3
		p[1] = u8(rgb >> 8) & 0xfc | b >> 4 & 3
		p[2] = u8(rgb) & 0xfc | b >> 2 & 3
		p[3] = 0xfc | b & 3
	}

	return encode_png(pixels, PNG_W, PNG_H, allocator), used, .None
}

read_png :: proc(mem: ^rico.Memory, data: []byte, allocator := context.allocator) -> (code: string, err: Png_Error) {
	img, perr := png.load_from_bytes(data, {.alpha_add_if_missing}, context.temp_allocator)
	if perr != nil || img.channels != 4 || img.depth != 8 {
		return "", .Not_A_Png
	}

	v1 := img.width == LABEL_W && img.height == LABEL_H
	if !v1 && (img.width != PNG_W || img.height != PNG_H) {
		return "", .Not_A_Cart
	}

	px := img.pixels[:]
	payload := make([]byte, img.width * img.height, context.temp_allocator)
	for &b, i in payload {
		p := px[i * 4:]
		b = (p[0] & 3) << 6 | (p[1] & 3) << 4 | (p[2] & 3) << 2 | p[3] & 3
	}

	magic := string(payload[:4])
	if magic != (MAGIC_V1 if v1 else MAGIC) {
		return "", .Not_A_Cart
	}

	size := int(get_u32(payload[4:]))
	packed_len := int(get_u32(payload[8:]))
	if packed_len > CAPACITY - PAYLOAD_HEADER {
		return "", .Not_A_Cart
	}

	text, ok := decompress(payload[PAYLOAD_HEADER:][:packed_len], size, context.temp_allocator)
	if !ok {
		return "", .Not_A_Cart
	}

	c, rok := read(mem, string(text), allocator)
	if !rok {
		return "", .Not_A_Cart
	}

	if v1 {
		return c, .None
	}

	at := PAYLOAD_HEADER + packed_len
	ram_len := int(get_u32(payload[at:]))
	sound_len := int(get_u32(payload[at + 4:]))
	if ram_len > rico.SOUND_RAM || sound_len > len(payload) - at - SOUND_HEADER {
		return "", .Not_A_Cart
	}

	ram, sok := decompress(payload[at + SOUND_HEADER:][:sound_len], ram_len, context.temp_allocator)
	if !sok {
		return "", .Not_A_Cart
	}

	copy(mem.sound_ram[:], ram)
	return c, .None
}

@(private)
put_u32 :: proc(out: ^[dynamic]byte, v: u32, big_endian: bool) {
	if big_endian {
		append(out, byte(v >> 24), byte(v >> 16), byte(v >> 8), byte(v))
	} else {
		append(out, byte(v), byte(v >> 8), byte(v >> 16), byte(v >> 24))
	}
}

@(private)
get_u32 :: proc(b: []byte) -> u32 {
	return u32(b[0]) | u32(b[1]) << 8 | u32(b[2]) << 16 | u32(b[3]) << 24
}

@(private)
encode_png :: proc(rgba: []byte, w, h: int, allocator := context.allocator) -> []byte {
	raw := make([dynamic]byte, 0, h * (w * 4 + 1), context.temp_allocator)
	for y in 0..<h {
		append(&raw, 0)
		append(&raw, ..rgba[y * w * 4:][:w * 4])
	}

	z := make([dynamic]byte, 0, len(raw) + len(raw) / 65535 * 5 + 16, context.temp_allocator)
	append(&z, 0x78, 0x01)

	rest := raw[:]
	for {
		n := min(len(rest), 65535)
		last := n == len(rest)

		append(&z, 1 if last else 0, byte(n), byte(n >> 8), byte(~n), byte(~n >> 8))
		append(&z, ..rest[:n])
		rest = rest[n:]

		if last {
			break
		}
	}
	put_u32(&z, hash.adler32(raw[:]), true)

	ihdr := make([dynamic]byte, 0, 13, context.temp_allocator)
	put_u32(&ihdr, u32(w), true)
	put_u32(&ihdr, u32(h), true)
	append(&ihdr, 8, 6, 0, 0, 0)

	out := make([dynamic]byte, 0, len(z) + 64, allocator)
	append(&out, "\x89PNG\r\n\x1a\n")
	chunk(&out, "IHDR", ihdr[:])
	chunk(&out, "IDAT", z[:])
	chunk(&out, "IEND", nil)

	return out[:]
}

@(private)
chunk :: proc(out: ^[dynamic]byte, kind: string, data: []byte) {
	put_u32(out, u32(len(data)), true)

	start := len(out)
	append(out, kind)
	append(out, ..data)

	put_u32(out, hash.crc32(out[start:]), true)
}

screenshot_png :: proc(rgb: []u32, w, h, scale: int, allocator := context.allocator) -> []byte {
	sw, sh := w * scale, h * scale
	rgba := make([]byte, sw * sh * 4, context.temp_allocator)

	for y in 0..<sh {
		for x in 0..<sw {
			c := rgb[(y / scale) * w + x / scale]
			p := rgba[(y * sw + x) * 4:]
			p[0] = u8(c >> 16)
			p[1] = u8(c >> 8)
			p[2] = u8(c)
			p[3] = 255
		}
	}

	return encode_png(rgba, sw, sh, allocator)
}