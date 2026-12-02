package editors_tests

import "core:testing"
import "rico16:editors"
import "rico16:rico"

@(test)
f_keys_pick_tabs :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)

	press(ed, {.F3})
	testing.expect_value(t, ed.tab, editors.Tab.Map)

	press(ed, {.F5})
	testing.expect_value(t, ed.tab, editors.Tab.Music)

	press(ed, {.F1})
	testing.expect_value(t, ed.tab, editors.Tab.Code)

	testing.expect(t, !editors.tab_key(ed, {.Enter}))
	testing.expect(t, editors.tab_key(ed, {.F2}))
	testing.expect_value(t, ed.tab, editors.Tab.Sprite)
}

@(test)
block_cursor :: proc(t: ^testing.T) {
	ed, rom := make_editors("A")
	defer free_editors(ed, rom)

	editors.draw(ed)
	mem := ed.mem

	x := editors.MARGIN
	y := editors.BAR_H + 2
	testing.expect_value(t, rico.pget(mem, x - 1, y), editors.ACCENT)
	testing.expect_value(t, rico.pget(mem, x - 1, y + rico.LINE_HEIGHT - 1), editors.ACCENT)
	testing.expect_value(t, rico.pget(mem, x - 1, y - 1), editors.BG)
	testing.expect_value(t, rico.pget(mem, x - 1, y + rico.LINE_HEIGHT), editors.BG)

	testing.expect_value(t, rico.pget(mem, x + 1, y + 1), editors.BG)
	testing.expect_value(t, rico.pget(mem, x, y + 1), editors.ACCENT)
}