package cart_tests

import "core:testing"
import "rico16:cart"

@(test)
bundle_roundtrip :: proc(t: ^testing.T) {
	exe := []byte{0x7f, 'E', 'L', 'F', 1, 2, 3}
	png := []byte{0x89, 'P', 'N', 'G', 9, 9}

	data := cart.bundle(exe, png, context.temp_allocator)
	testing.expect_value(t, len(data), len(exe) + len(png) + 8)
	testing.expect_value(t, string(data[:len(exe)]), string(exe))

	got, ok := cart.unbundle(data)
	testing.expect(t, ok)
	testing.expect_value(t, string(got), string(png))
}

@(test)
plain_binary :: proc(t: ^testing.T) {
	_, ok := cart.unbundle([]byte{0x7f, 'E', 'L', 'F', 1, 2, 3, 4, 5, 6})
	testing.expect(t, !ok)

	_, ok = cart.unbundle([]byte{'R', '1', '6', 'X'})
	testing.expect(t, !ok)

	_, ok = cart.unbundle([]byte{1, 2, 0xff, 0, 0, 0, 'R', '1', '6', 'X'})
	testing.expect(t, !ok)
}