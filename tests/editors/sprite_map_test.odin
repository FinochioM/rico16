package editors_tests

import "core:testing"
import "rico16:editors"
import "rico16:platform"
import "rico16:rico"

click :: proc(ed: ^editors.Editors, x, y: int, b: platform.Mouse_Button = .Left) {
	editors.update(ed, {mouse = {x = x, y = y, buttons = {b}}})
	editors.update(ed, {mouse = {x = x, y = y}})
}

@(test)
sprite_painting :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)
	ed.tab = .Sprite

	sw := editors.SWATCHES
	click(ed, sw.x + 1 * editors.SWATCH + 1, sw.y + 2 * editors.SWATCH + 1)
	testing.expect_value(t, ed.color, 9)

	c := editors.CANVAS
	click(ed, c.x + 2 * editors.ZOOM + 3, c.y + 3 * editors.ZOOM + 3)
	testing.expect_value(t, rom.sprites[0][3 * rico.SPRITE_SIZE + 2], 9)

	ed.color = 0
	click(ed, c.x + 2 * editors.ZOOM + 3, c.y + 3 * editors.ZOOM + 3, .Right)
	testing.expect_value(t, ed.color, 9)

	ed.color = 4
	click(ed, editors.FILL.x + 1, editors.FILL.y + 1)
	testing.expect_value(t, ed.tool, editors.Tool.Fill)
	click(ed, c.x + 1, c.y + 1)
	testing.expect_value(t, rom.sprites[0][0], 4)
	testing.expect_value(t, rom.sprites[0][255], 4)
	testing.expect_value(t, rom.sprites[0][3 * rico.SPRITE_SIZE + 2], 9)

	click(ed, editors.PAL_DOWN.x + 1, editors.PAL_DOWN.y + 1)
	testing.expect_value(t, rom.sprite_pal[0], 15)
	click(ed, editors.PAL_UP.x + 1, editors.PAL_UP.y + 1)
	testing.expect_value(t, rom.sprite_pal[0], 0)
}

@(test)
sheet_and_pages :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)
	ed.tab = .Sprite

	p := editors.page_rect(2)
	click(ed, p.x + 1, p.y + 1)
	testing.expect_value(t, ed.page, 2)

	click(ed, editors.SHEET.x + 5 * rico.SPRITE_SIZE + 2, editors.SHEET.y + rico.SPRITE_SIZE + 2)
	testing.expect_value(t, ed.sprite, 2 * editors.PAGE_SPRITES + rico.SHEET_COLS + 5)

	press(ed, {.Down})
	press(ed, {.Right})
	testing.expect_value(t, ed.sprite, 2 * editors.PAGE_SPRITES + 2 * rico.SHEET_COLS + 6)
}

@(test)
map_painting :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)
	ed.tab = .Map
	ed.sprite = 7

	l := editors.layer_rect(2)
	click(ed, l.x + 1, l.y + 1)
	testing.expect_value(t, ed.layer, 2)

	v := editors.MAP_VIEW
	click(ed, v.x + 3 * rico.SPRITE_SIZE + 1, v.y + 1 * rico.SPRITE_SIZE + 1)
	testing.expect_value(t, rico.mget(rom, 2, 3, 1), 7)
	testing.expect_value(t, rico.mget(rom, 0, 3, 1), 0)

	press(ed, {.Right})
	testing.expect_value(t, ed.map_x, rico.SPRITE_SIZE)

	ed.sprite = 0
	click(ed, v.x + 2 * rico.SPRITE_SIZE + 1, v.y + 1 * rico.SPRITE_SIZE + 1, .Right)
	testing.expect_value(t, ed.sprite, 7)

	editors.update(ed, {mouse = {x = 100, y = 60, buttons = {.Middle}}})
	editors.update(ed, {mouse = {x = 116, y = 60, buttons = {.Middle}}})
	testing.expect_value(t, ed.map_x, 0)

	press(ed, {.Up})
	testing.expect_value(t, ed.map_y, 0)
}