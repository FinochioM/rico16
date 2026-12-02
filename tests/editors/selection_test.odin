package editors_tests

import "core:testing"
import "rico16:editors"

@(test)
select_copy_paste :: proc(t: ^testing.T) {
	ed, rom := make_editors("hello world")
	defer free_editors(ed, rom)

	for _ in 0..<5 {
		press(ed, {.Right}, mods = {.Shift})
	}
	testing.expect_value(t, ed.code.anchor, 0)
	testing.expect_value(t, ed.code.cursor, 5)

	action := editors.update(ed, {shortcut = 'c'})
	testing.expect_value(t, action, editors.Action.Copy)
	testing.expect_value(t, string(ed.code.copied[:]), "hello")

	press(ed, typed = "bye")
	testing.expect_value(t, text(ed), "bye world")

	press(ed, {.End})
	editors.update(ed, {shortcut = 'v', clipboard = "\r\nhi"})
	testing.expect_value(t, text(ed), "bye world\nhi")

	editors.update(ed, {shortcut = 'a'})
	testing.expect_value(t, editors.update(ed, {shortcut = 'x'}), editors.Action.Copy)
	testing.expect_value(t, text(ed), "")
	testing.expect_value(t, string(ed.code.copied[:]), "bye world\nhi")

	editors.set_code(ed, "abcdef")
	press(ed, {.End}, mods = {.Shift})
	press(ed, {.Left})
	testing.expect_value(t, ed.code.anchor, -1)
	press(ed, {.Home}, mods = {.Shift})
	press(ed, {.Backspace})
	testing.expect_value(t, text(ed), "f")
}

@(test)
undo_redo :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)

	press(ed, typed = "ab")
	press(ed, typed = "c")
	press(ed, {.Enter})
	press(ed, typed = "d")
	testing.expect_value(t, text(ed), "abc\nd")

	editors.update(ed, {shortcut = 'z'})
	testing.expect_value(t, text(ed), "abc\n")
	editors.update(ed, {shortcut = 'z'})
	testing.expect_value(t, text(ed), "abc")
	editors.update(ed, {shortcut = 'z'})
	testing.expect_value(t, text(ed), "")
	editors.update(ed, {shortcut = 'z'})
	testing.expect_value(t, text(ed), "")

	editors.update(ed, {shortcut = 'y'})
	testing.expect_value(t, text(ed), "abc")
	editors.update(ed, {shortcut = 'z', mods = {.Shift}})
	testing.expect_value(t, text(ed), "abc\n")

	press(ed, typed = "x")
	editors.update(ed, {shortcut = 'y'})
	testing.expect_value(t, text(ed), "abc\nx")
	testing.expect(t, ed.code.changed)
}

@(test)
mouse_drag_selects :: proc(t: ^testing.T) {
	ed, rom := make_editors("one two")
	defer free_editors(ed, rom)

	y := editors.BAR_H + 4
	editors.update(ed, {mouse = {x = 0, y = y, buttons = {.Left}}})
	editors.update(ed, {mouse = {x = 200, y = y, buttons = {.Left}}})
	editors.update(ed, {mouse = {x = 200, y = y}})

	testing.expect_value(t, ed.code.anchor, 0)
	testing.expect_value(t, ed.code.cursor, 7)
}