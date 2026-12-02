package editors_tests

import "core:testing"
import "rico16:editors"
import "rico16:rico"

@(test)
sfx_editing :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)
	ed.tab = .Sfx

	sq := editors.wave_button(int(rico.Wave.Square))
	click(ed, sq.x + 1, sq.y + 1)
	vib := editors.fx_button(int(rico.Effect.Vibrato))
	click(ed, vib.x + 1, vib.y + 1)

	pa := editors.PITCH_AREA
	x := 3 * editors.NOTE_W + 2
	click(ed, x, pa.y + pa.h - 1 - 40)

	n := rom.sfx[0].notes[3]
	testing.expect_value(t, n.pitch, 40)
	testing.expect_value(t, n.wave, rico.Wave.Square)
	testing.expect_value(t, n.fx, rico.Effect.Vibrato)
	testing.expect_value(t, n.vol, 5)

	click(ed, x, editors.VOL_AREA.y)
	testing.expect_value(t, rom.sfx[0].notes[3].vol, 7)
	click(ed, x, pa.y + 10, .Right)
	testing.expect_value(t, rom.sfx[0].notes[3].vol, 0)

	click(ed, editors.SPEED_UP.x + 1, editors.SPEED_UP.y + 1)
	testing.expect_value(t, rom.sfx[0].speed, 17)
	click(ed, editors.LOOP_END_UP.x + 1, editors.LOOP_END_UP.y + 1)
	testing.expect_value(t, rom.sfx[0].loop_end, 1)
	press(ed, {.Right})
	testing.expect_value(t, ed.sfx, 1)

	press(ed, typed = " ")
	testing.expect_value(t, ed.mem.channels[0].sfx, 1)
	testing.expect_value(t, rom.channels[0].sfx, -1)
	press(ed, typed = " ")
	testing.expect_value(t, ed.mem.channels[0].sfx, -1)
}

@(test)
music_editing :: proc(t: ^testing.T) {
	ed, rom := make_editors("")
	defer free_editors(ed, rom)
	ed.tab = .Music

	click(ed, editors.BRUSH_UP.x + 1, editors.BRUSH_UP.y + 1)
	click(ed, editors.BRUSH_UP.x + 1, editors.BRUSH_UP.y + 1)
	testing.expect_value(t, ed.brush, 2)

	c := editors.cell_rect(1, 3)
	click(ed, c.x + 1, c.y + 1)
	testing.expect_value(t, rom.patterns[1].sfx[3], 2)
	testing.expect_value(t, ed.pattern, 1)

	click(ed, c.x + 1, c.y + 1, .Right)
	testing.expect_value(t, rom.patterns[1].sfx[3], -1)

	f := editors.flag_rect(1, .Loop_End)
	click(ed, f.x + 1, f.y + 1)
	testing.expect(t, .Loop_End in rom.patterns[1].flags)
	click(ed, f.x + 1, f.y + 1)
	testing.expect(t, .Loop_End not_in rom.patterns[1].flags)

	click(ed, c.x + 1, c.y + 1)
	press(ed, typed = " ")
	testing.expect_value(t, ed.mem.music.pattern, 1)
	press(ed, typed = " ")
	testing.expect_value(t, ed.mem.music.pattern, -1)

	press(ed, {.Page_Down})
	press(ed, {.Page_Down})
	press(ed, {.Page_Down})
	press(ed, {.Page_Down})
	testing.expect_value(t, ed.music_top, rico.MAX_PATTERNS - editors.MUSIC_ROWS)
}