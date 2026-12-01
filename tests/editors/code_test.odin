package editors_tests

import "core:testing"
import "rico16:editors"
import "rico16:platform"
import "rico16:rico"

make_editors :: proc(code: string) -> (ed: ^editors.Editors, rom: ^rico.Memory) {
	rom = new(rico.Memory)
	rico.init(rom, .Standard)

	ed = new(editors.Editors)
	editors.init(ed, rom)
	editors.set_code(ed, code)

	return
}

free_editors :: proc(ed: ^editors.Editors, rom: ^rico.Memory) {
	editors.destroy(ed)
	free(ed)
	free(rom)
}

press :: proc(ed: ^editors.Editors, keys: platform.Keys = {}, typed := "", mods: platform.Mods = {}) {
	editors.update(ed, {keys = keys, typed = typed, mods = mods})
}

text :: proc(ed: ^editors.Editors) -> string {
	return string(ed.code.text[:])
}

@(test)
typing_and_enter :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)

	press(ed, typed = "x = 1")
	press(ed, {.Enter})
	press(ed, typed = "y")

	testing.expect_value(t, text(ed), "x = 1\ny")
	testing.expect_value(t, ed.code.cursor, 7)
	testing.expect(t, ed.code.changed)

	editors.set_code(ed, "  a")
	press(ed, {.End})
	press(ed, {.Enter})
	press(ed, typed = "b")
	testing.expect_value(t, text(ed), "  a\n  b")

	press(ed, {.Tab})
	testing.expect_value(t, text(ed), "  a\n  b  ")
}

@(test)
backspace_and_delete :: proc(t: ^testing.T) {
	ed, rom := make_editors("ab\ncd")
	defer free_editors(ed, rom)

	press(ed, {.Down})
	testing.expect_value(t, ed.code.cursor, 3)

	press(ed, {.Backspace})
	testing.expect_value(t, text(ed), "abcd")
	testing.expect_value(t, ed.code.cursor, 2)
	testing.expect_value(t, len(ed.code.lines), 1)

	press(ed, {.Delete})
	testing.expect_value(t, text(ed), "abd")

	press(ed, {.Home})
	press(ed, {.Backspace})
	testing.expect_value(t, text(ed), "abd")
}

@(test)
moving_around :: proc(t: ^testing.T) {
	ed, rom := make_editors("hello\nhi\nworld")
	defer free_editors(ed, rom)

	press(ed, {.End})
	testing.expect_value(t, ed.code.cursor, 5)

	press(ed, {.Down})
	testing.expect_value(t, ed.code.cursor, 8)
	press(ed, {.Up})
	testing.expect_value(t, ed.code.cursor, 5)

	press(ed, {.End}, mods = {.Ctrl})
	testing.expect_value(t, ed.code.cursor, 14)
	press(ed, {.Home}, mods = {.Ctrl})
	testing.expect_value(t, ed.code.cursor, 0)

	press(ed, {.Page_Down})
	testing.expect_value(t, ed.code.cursor, 9)

	press(ed, {.Right})
	press(ed, {.Left})
	press(ed, {.Left})
	testing.expect_value(t, ed.code.cursor, 8)
}

@(test)
mouse_and_shortcuts :: proc(t: ^testing.T) {
	ed, rom := make_editors("one\ntwo\nthree")
	defer free_editors(ed, rom)

	y := editors.BAR_H + 2 + 2 * rico.LINE_HEIGHT + 2
	editors.update(ed, {mouse = {x = 0, y = y, buttons = {.Left}}})
	testing.expect_value(t, ed.code.cursor, 8)

	testing.expect_value(t, editors.update(ed, {shortcut = 's'}), editors.Action.Save)
	testing.expect_value(t, editors.update(ed, {shortcut = 'r'}), editors.Action.Run)

	editors.update(ed, {shortcut = '2'})
	testing.expect_value(t, ed.tab, editors.Tab.Sprite)

	editors.update(ed, {mouse = {x = 5, y = 3, buttons = {.Left}}})
	testing.expect_value(t, ed.tab, editors.Tab.Code)
}