package rico_tests

import "core:testing"
import "rico16:rico"

@(test)
blit_parts :: proc(t: ^testing.T) {
	mem := new(rico.Memory)
	defer free(mem)
	rico.init(mem, .Standard)

	N :: rico.NO_COLOR
	px := [?]u8{
		1, 2, 3,
		4, N, 6,
	}
	img := rico.Image{3, 2, px[:]}

	rico.cls(mem, 9)
	rico.draw_image(mem, img, 10, 20)
	testing.expect_value(t, rico.pget(mem, 10, 20), 1)
	testing.expect_value(t, rico.pget(mem, 12, 21), 6)
	testing.expect_value(t, rico.pget(mem, 11, 21), 9)
	testing.expect_value(t, rico.pget(mem, 13, 20), 9)

	rico.cls(mem, 9)
	rico.blit(mem, img, 0, 0, 1, 0, 2, 1)
	testing.expect_value(t, rico.pget(mem, 0, 0), 2)
	testing.expect_value(t, rico.pget(mem, 1, 0), 3)
	testing.expect_value(t, rico.pget(mem, 2, 0), 9)
	testing.expect_value(t, rico.pget(mem, 0, 1), 9)

	rico.blit(mem, img, 0, 0, 2, 0, 5, 5)
	rico.draw_image(mem, img, -2, -1)
	rico.draw_image(mem, img, 255, 223)
	testing.expect_value(t, rico.pget(mem, 0, 0), 6)
	testing.expect_value(t, rico.pget(mem, 255, 223), 1)
}

@(test)
load_png :: proc(t: ^testing.T) {
	mem := new(rico.Memory)
	defer free(mem)
	rico.init(mem, .Standard)

	_, ok := rico.load_image(mem, nil)
	testing.expect(t, !ok)

	img: rico.Image
	img, ok = rico.load_image(mem, #load("../../assets/fonts/everyday-slight.png"))
	defer rico.image_delete(img)

	testing.expect(t, ok)
	testing.expect_value(t, img.w, 56)
	testing.expect_value(t, img.h, 105)
	testing.expect_value(t, img.px[0], rico.nearest_color(mem, 0xbbbbbb))
	testing.expect_value(t, img.px[2 * 56 + 2], rico.nearest_color(mem, 0x000000))
	testing.expect_value(t, img.px[1 * 56 + 1], rico.NO_COLOR)
}