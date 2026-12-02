package editors_tests

import "core:testing"
import "rico16:editors"
import "rico16:rico"

@(test)
stretch_parts :: proc(t: ^testing.T) {
	mem := new(rico.Memory)
	defer free(mem)
	rico.init(mem, .Standard)

	row := [?]u8{1, 2, 3, 4, 5, 6}
	img := rico.Image{3, 2, row[:]}

	editors.hslice(mem, img, 0, 0, 6, 1, 1)
	got := [6]u8{}
	for x in 0..<6 {
		got[x] = rico.pget(mem, x, 0)
	}
	testing.expect_value(t, got, [6]u8{4, 5, 5, 5, 5, 6})

	N :: rico.NO_COLOR
	box := [?]u8{
		1, 2, 3,
		4, N, 6,
		7, 8, 9,
	}
	frame := rico.Image{3, 3, box[:]}

	rico.cls(mem, 15)
	editors.nine(mem, frame, 10, 10, 5, 4)
	testing.expect_value(t, rico.pget(mem, 10, 10), 1)
	testing.expect_value(t, rico.pget(mem, 14, 10), 3)
	testing.expect_value(t, rico.pget(mem, 10, 13), 7)
	testing.expect_value(t, rico.pget(mem, 14, 13), 9)
	testing.expect_value(t, rico.pget(mem, 12, 10), 2)
	testing.expect_value(t, rico.pget(mem, 12, 13), 8)
	testing.expect_value(t, rico.pget(mem, 10, 12), 4)
	testing.expect_value(t, rico.pget(mem, 14, 11), 6)
	testing.expect_value(t, rico.pget(mem, 12, 12), 15)
}

@(test)
skinned_button_rows :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)

	px: [24]u8
	for &c, i in px {
		c = u8(7 + i / 8)
	}
	ed.skin[.Button] = rico.Image{1, 24, px[:]}
	defer ed.skin[.Button] = {}

	press(ed, {.F2})
	editors.draw(ed)
	testing.expect_value(t, rico.pget(ed.mem, editors.FILL.x, editors.FILL.y), 7)
	testing.expect_value(t, rico.pget(ed.mem, editors.PEN.x, editors.PEN.y), 9)

	editors.update(ed, {mouse = {x = editors.FILL.x + 1, y = editors.FILL.y + 1}})
	editors.draw(ed)
	testing.expect_value(t, rico.pget(ed.mem, editors.FILL.x, editors.FILL.y), 8)
	testing.expect_value(t, ed.pointer, editors.Pointer.Hand)
}