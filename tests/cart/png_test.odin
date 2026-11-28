package cart_tests

import "core:image/png"
import "core:testing"
import "rico16:cart"
import "rico16:rico"

@(test)
lz_round_trip :: proc(t: ^testing.T) {
	src := make([dynamic]byte, context.temp_allocator)
	for i in 0..<5000 {
		append(&src, byte('0' + i % 7))
	}
	for i in 0..<300 {
		append(&src, byte(i * 31 % 251))
	}
	append(&src, "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")

	packed := cart.compress(src[:], context.temp_allocator)
	testing.expect(t, len(packed) < len(src) / 4, "repeats get smaller")

	out, ok := cart.decompress(packed, len(src), context.temp_allocator)
	testing.expect(t, ok)
	testing.expect(t, string(out) == string(src[:]))

	_, bad := cart.decompress(packed[:len(packed) - 1], len(src), context.temp_allocator)
	testing.expect(t, !bad, "cut data fails")
}

@(test)
png_round_trip :: proc(t: ^testing.T) {
	a := new(rico.Memory)
	defer free(a)
	b := new(rico.Memory)
	defer free(b)

	rico.init(a, .Standard)
	rico.sset(a, 5, 5, 12)
	rico.sprpal(a, 0, 2)
	rico.mset(a, 2, 3, 4, 77)
	rico.sfx_note(a, 1, 0, {pitch = 40, wave = .Saw, vol = 5})
	rico.set_pattern(a, 0, {1, -1, -1, -1})

	label := make([]u32, cart.CAPACITY, context.temp_allocator)
	for &c in label {
		c = 0x2e2a3f
	}

	code := "function _draw() cls(2) end\n"
	data, used, err := cart.write_png(a, code, label, context.temp_allocator)
	testing.expect_value(t, err, cart.Png_Error.None)
	testing.expect(t, used > cart.PAYLOAD_HEADER && used < 1000)

	img, perr := png.load_from_bytes(data, {}, context.temp_allocator)
	testing.expect(t, perr == nil, "any png reader can open it")
	testing.expect_value(t, img.width, cart.LABEL_W)

	rico.init(b, .Standard)
	got, rerr := cart.read_png(b, data, context.temp_allocator)
	testing.expect_value(t, rerr, cart.Png_Error.None)
	testing.expect_value(t, got, code)
	testing.expect(t, b.sprites == a.sprites, "sprites")
	testing.expect(t, b.sprite_pal == a.sprite_pal, "sprite palettes")
	testing.expect(t, b.maps == a.maps, "maps")
	testing.expect(t, b.sfx == a.sfx, "sfx")
	testing.expect(t, b.patterns == a.patterns, "patterns")

	_, nerr := cart.read_png(b, data[:100], context.temp_allocator)
	testing.expect_value(t, nerr, cart.Png_Error.Not_A_Png)
}

@(test)
png_too_big :: proc(t: ^testing.T) {
	mem := new(rico.Memory)
	defer free(mem)
	rico.init(mem, .Standard)

	seed := u32(12345)
	for y in 0..<512 {
		for x in 0..<256 {
			seed ~= seed << 13
			seed ~= seed >> 17
			seed ~= seed << 5
			rico.sset(mem, x, y, u8(seed & 15))
		}
	}

	_, used, err := cart.write_png(mem, "", nil, context.temp_allocator)
	testing.expect_value(t, err, cart.Png_Error.Too_Big)
	testing.expect(t, used > cart.CAPACITY)
}