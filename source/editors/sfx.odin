package editors

import "core:fmt"
import "core:strings"
import "rico16:rico"

Sfx_Row :: enum u8 {
	Vol, Arp, Pitch, Source,
}

Canvas :: enum u8 {
	Main, Arp, Pitch,
}

ROW_NAMES := [Sfx_Row]string {
	.Vol = "vol",
	.Arp = "arp",
	.Pitch = "pitch",
	.Source = "src",
}

LED_COLORS := [Sfx_Row][2]u8 {
	.Vol = {6, 4},
	.Arp = {8, 9},
	.Pitch = {14, 15},
	.Source = {11, 12},
}

NOTE_NAMES := [12]string{"c-", "c#", "d-", "d#", "e-", "f-", "f#", "g-", "g#", "a-", "a#", "b-"}
BLACK_NOTES :: bit_set[0..<12]{1, 3, 6, 8, 10}
LOW_KEYS :: "zsxdcvgbhnjm"
HIGH_KEYS :: "q2w3er5t6y7u"
WHITE_KEYS := [7]int{0, 2, 4, 5, 7, 9, 11}

ON :: 9
INK :: 0
LED_OFF :: 2
MARK :: 11

STRIP :: 36
LED_W :: 4
GRID_W :: rico.SFX_STEPS * LED_W + 1
OCTAVE_W :: 28
BLACK_H :: 12
OCTAVES :: 8

SELECTOR :: Rect{5, 12, 78, 31}
SFX_CELLS :: Rect{9, 23, 69, 15}
SPEED_BAR :: Rect{57, 14, 23, 5}
PIANO :: Rect{16, 192, OCTAVES * OCTAVE_W, 20}
ECHO_SWITCH :: Rect{90, 41, 18, rico.LINE_HEIGHT}

canvas_rect :: proc(c: Canvas) -> Rect {
	switch c {
	case .Main:
		return {87, 12, STRIP + GRID_W, 67}
	case .Arp:
		return {87, 84, STRIP + GRID_W, 49}
	case .Pitch:
		return {87, 138, STRIP + GRID_W, 49}
	}

	return {}
}

canvas_row :: proc(ed: ^Editors, c: Canvas) -> Sfx_Row {
	switch c {
	case .Main:
		return ed.sfx_row
	case .Arp:
		return .Arp
	case .Pitch:
		return .Pitch
	}

	return .Vol
}

row_levels :: proc(r: Sfx_Row) -> (lo, count: int) {
	switch r {
	case .Vol, .Arp:
		return 0, 16
	case .Pitch:
		return -8, 16
	case .Source:
		return 0, rico.NOISE_SLOT + 1
	}

	return 0, 16
}

grid_rect :: proc(c: Canvas, r: Sfx_Row) -> (g: Rect, pitch: int) {
	cr := canvas_rect(c)
	_, count := row_levels(r)
	pitch = (cr.h - 1) / count
	h := count * pitch + 1

	return {cr.x + STRIP, cr.y + cr.h - h, GRID_W, h}, pitch
}

grid_cell :: proc(ed: ^Editors, g: Rect, pitch, count: int) -> (step, level: int) {
	step = clamp((ed.mouse.x - g.x) / LED_W, 0, rico.SFX_STEPS - 1)
	level = clamp((g.y + g.h - 2 - ed.mouse.y) / pitch, 0, count - 1)
	return
}

label_rect :: proc(c: Canvas, i: int) -> Rect {
	cr := canvas_rect(c)
	return {cr.x + 3 + i * 16, cr.y + 2, 14, rico.LINE_HEIGHT}
}

switch_rect :: proc(c: Canvas) -> Rect {
	cr := canvas_rect(c)
	return {cr.x + 3, cr.y + 11, 18, rico.LINE_HEIGHT}
}

loop_rect :: proc(c: Canvas, i: int) -> Rect {
	cr := canvas_rect(c)
	return {cr.x + 3 + i % 2 * 18, cr.y + cr.h - 20 + i / 2 * 9, 5, rico.LINE_HEIGHT}
}

row_offset :: proc(r: Sfx_Row) -> int {
	switch r {
	case .Vol:
		return int(offset_of(rico.Sfx, vol))
	case .Arp:
		return int(offset_of(rico.Sfx, arp))
	case .Pitch:
		return int(offset_of(rico.Sfx, pitch))
	case .Source:
		return int(offset_of(rico.Sfx, source))
	}

	return 0
}

row_value :: proc(s: ^rico.Sfx, r: Sfx_Row, step: int) -> int {
	switch r {
	case .Vol:
		return int(s.vol[step])
	case .Arp:
		return int(s.arp[step])
	case .Pitch:
		return int(s.pitch[step])
	case .Source:
		return int(s.source[step])
	}

	return 0
}

cell_rect :: proc(i: int) -> Rect {
	g := i / 16
	r := i % 16 / 4
	c := i % 4
	return {SFX_CELLS.x + g * 18 + c * 4, SFX_CELLS.y + r * 4, 4, 4}
}

piano_key :: proc(x, y: int) -> int {
	ox := x % OCTAVE_W
	note := x / OCTAVE_W * 12

	if y < BLACK_H {
		switch ox {
		case 2, 3:
			return note + 1
		case 6, 7:
			return note + 3
		case 14, 15:
			return note + 6
		case 18, 19:
			return note + 8
		case 22, 23:
			return note + 10
		}
	}

	return note + WHITE_KEYS[ox / 4]
}

note_name :: proc(note: int) -> string {
	return fmt.tprintf("%s%d", NOTE_NAMES[note % 12], note / 12)
}

@(private)
sfx_set :: proc(ed: ^Editors, at, v: int) {
	art_set(ed, &ed.sfx_undo, .Sfx, ed.sfx, at, v & 0xff)
}

@(private)
sfx_put_all :: proc(ed: ^Editors, s: rico.Sfx) {
	s := s
	bytes := transmute([size_of(rico.Sfx)]u8)s
	for b, i in bytes {
		sfx_set(ed, i, int(b))
	}
}

sfx_preview :: proc(ed: ^Editors, note: int) {
	mem := ed.mem
	rico.sound_sync(mem, ed.rom)

	rico.sfx_play(mem, ed.sfx, 0, note)
	ed.playing = true
}

sfx_watch :: proc(ed: ^Editors) {
	if !ed.playing {
		return
	}

	rico.sound_sync(ed.mem, ed.rom)

	c := &ed.mem.dsp.chans[0]
	if !c.on || c.step >= rico.SFX_STEPS {
		rico.sfx_stop(ed.mem, 0)
		ed.playing = false
	}
}

@(private)
play_key :: proc(ed: ^Editors, note: int) {
	n := clamp(note, 0, rico.MAX_NOTE)
	art_begin(&ed.sfx_undo)
	sfx_set(ed, int(offset_of(rico.Sfx, note)), n)
	sfx_preview(ed, n)
}

@(private)
sfx_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse
	u := &ed.sfx_undo

	art_keys(ed, u, input)

	if clicked(ed, .Left) || input.shortcut != 0 || k != {} {
		art_begin(u)
	}

	if .Left in k {ed.sfx = (ed.sfx + rico.MAX_SFX - 1) % rico.MAX_SFX}
	if .Right in k {ed.sfx = (ed.sfx + 1) % rico.MAX_SFX}

	for i in 0..<rico.MAX_SFX {
		if pressed_on(ed, cell_rect(i)) {
			ed.sfx = i
		}
	}

	s := &ed.rom.sfx[ed.sfx]

	switch input.shortcut {
	case 'c':
		ed.sfx_clip = s^
		ed.sfx_copied = true
	case 'x':
		ed.sfx_clip = s^
		ed.sfx_copied = true
		sfx_put_all(ed, rico.SFX_DEFAULT)
	case 'v':
		if ed.sfx_copied {
			sfx_put_all(ed, ed.sfx_clip)
		}
	}

	if .Delete in k {
		sfx_put_all(ed, rico.SFX_DEFAULT)
	}

	if input.shortcut == 0 {
		octave := int(s.note) / 12 * 12
		for ch in input.typed {
			if ch == ' ' {
				sfx_preview(ed, int(s.note))
			} else if ch == 'Z' {
				play_key(ed, int(s.note) - 12)
			} else if ch == 'X' {
				play_key(ed, int(s.note) + 12)
			} else if low := strings.index_rune(LOW_KEYS, ch); low >= 0 {
				play_key(ed, octave + low)
			} else if high := strings.index_rune(HIGH_KEYS, ch); high >= 0 {
				play_key(ed, octave + 12 + high)
			}
		}
	}

	if .Left in m.buttons && inside(ed, SPEED_BAR) {
		v := clamp((m.x - SPEED_BAR.x) / 3 + 1, 1, rico.MAX_SPEED)
		sfx_set(ed, int(offset_of(rico.Sfx, speed)), v)
	}

	samples_update(ed)

	if pressed_on(ed, label_rect(.Main, 0)) {
		ed.sfx_row = .Vol
	}
	if pressed_on(ed, label_rect(.Main, 1)) {
		ed.sfx_row = .Source
	}
	if pressed_on(ed, switch_rect(.Arp)) {
		sfx_set(ed, int(offset_of(rico.Sfx, arp_down)), 0 if s.arp_down else 1)
	}
	if pressed_on(ed, switch_rect(.Pitch)) {
		sfx_set(ed, int(offset_of(rico.Sfx, coarse)), 0 if s.coarse else 1)
	}

	if pressed_on(ed, ECHO_SWITCH) {
		sfx_set(ed, int(offset_of(rico.Sfx, echo)), 0 if s.echo else 1)
	}

	for c in Canvas {
		row := canvas_row(ed, c)
		lo, count := row_levels(row)
		g, pitch := grid_rect(c, row)

		if .Left in m.buttons && inside(ed, g) {
			step, level := grid_cell(ed, g, pitch, count)
			sfx_set(ed, row_offset(row) + step, level + lo)
		}

		loop := s.loops[row]
		at := int(offset_of(rico.Sfx, loops)) + int(row) * 2
		start := int(loop.start)
		size := int(loop.size)

		if pressed_on(ed, loop_rect(c, 0)) {
			start = max(start - 1, 0)
		}
		if pressed_on(ed, loop_rect(c, 1)) {
			start = min(start + 1, rico.SFX_STEPS - 1)
		}
		if pressed_on(ed, loop_rect(c, 2)) {
			size = max(size - 1, 0)
		}
		if pressed_on(ed, loop_rect(c, 3)) {
			size += 1
		}

		sfx_set(ed, at, start)
		sfx_set(ed, at + 1, min(size, rico.SFX_STEPS - start))
	}

	if pressed_on(ed, PIANO) {
		play_key(ed, piano_key(m.x - PIANO.x, m.y - PIANO.y))
	}
}

@(private)
inset :: proc(ed: ^Editors, r: Rect) {
	if has(ed, .Layout_Sfx) {
		return
	}

	mem := ed.mem
	rico.rectfill(mem, r.x - 1, r.y - 1, r.x + r.w - 1, r.y + r.h - 1, INK)
	rico.line(mem, r.x, r.y + r.h, r.x + r.w, r.y + r.h, DIM)
	rico.line(mem, r.x + r.w, r.y, r.x + r.w, r.y + r.h, DIM)
}

@(private)
text_button :: proc(ed: ^Editors, r: Rect, s: string, on: bool) {
	col: u8 = DIM
	if inside(ed, r) {
		ed.pointer = .Hand
		col = TEXT
	}
	if on {
		col = ON
	}

	rico.print(ed.mem, s, r.x, r.y, col)
}

@(private)
sfx_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	s := &ed.rom.sfx[ed.sfx]

	inset(ed, SELECTOR)
	rico.print(mem, "idx", SELECTOR.x + 3, SELECTOR.y + 2, DIM)
	rico.print(mem, fmt.tprintf("%02d", ed.sfx), SELECTOR.x + 19, SELECTOR.y + 2, ON)
	rico.print(mem, "spd", SELECTOR.x + 36, SELECTOR.y + 2, DIM)

	if inside(ed, SPEED_BAR) {
		ed.pointer = .Hand
	}

	for i in 0..<rico.MAX_SPEED {
		x := SPEED_BAR.x + i * 3
		col: u8 = LED_OFF
		if inside(ed, {x, SPEED_BAR.y, 3, SPEED_BAR.h}) {
			col = DIM
		}
		if i < int(s.speed) {
			col = ON
		}
		rico.rectfill(mem, x, SPEED_BAR.y, x + 1, SPEED_BAR.y + SPEED_BAR.h - 1, col)
	}

	for i in 0..<rico.MAX_SFX {
		r := cell_rect(i)
		col: u8 = LED_OFF
		if ed.rom.sfx[i] != rico.SFX_DEFAULT {
			col = TEXT
		}
		if inside(ed, r) {
			ed.pointer = .Hand
			col = DIM
		}
		if i == ed.sfx {
			col = ON
		}
		rico.rectfill(mem, r.x, r.y, r.x + 2, r.y + 2, col)
	}

	for c in Canvas {
		draw_canvas(ed, c)
	}

	samples_draw(ed)

	draw_piano(ed)
}

@(private)
draw_canvas :: proc(ed: ^Editors, c: Canvas) {
	mem := ed.mem
	s := &ed.rom.sfx[ed.sfx]
	row := canvas_row(ed, c)
	cr := canvas_rect(c)

	inset(ed, cr)

	switch c {
	case .Main:
		text_button(ed, label_rect(c, 0), "vol", row == .Vol)
		text_button(ed, label_rect(c, 1), "src", row == .Source)
		text_button(ed, ECHO_SWITCH, "echo", s.echo)
	case .Arp:
		rico.print(mem, "arp", cr.x + 3, cr.y + 2, DIM)
		text_button(ed, switch_rect(c), "down", s.arp_down)
	case .Pitch:
		rico.print(mem, "pitch", cr.x + 3, cr.y + 2, DIM)
		text_button(ed, switch_rect(c), "x16", s.coarse)
	}

	loop := s.loops[row]
	rico.print(mem, "loop", cr.x + 3, cr.y + cr.h - 29, DIM)
	for i in 0..<4 {
		text_button(ed, loop_rect(c, i), "<" if i % 2 == 0 else ">", false)
	}
	rico.print(mem, fmt.tprintf("%02d", loop.start), cr.x + 10, cr.y + cr.h - 20, TEXT)
	rico.print(mem, fmt.tprintf("%02d", loop.size), cr.x + 10, cr.y + cr.h - 11, TEXT)

	lo, count := row_levels(row)
	g, pitch := grid_rect(c, row)
	colors := LED_COLORS[row]
	zero := -lo

	playing := -1
	if ed.playing {
		playing = rico.row_pos(loop, ed.mem.dsp.chans[0].step)
	}

	for step in 0..<rico.SFX_STEPS {
		v := row_value(s, row, step) - lo
		x := g.x + 1 + step * LED_W
		edge := loop.size > 0 && (step == int(loop.start) || step == int(loop.start) + int(loop.size) - 1)

		for level in 0..<count {
			y := g.y + g.h - 1 - (level + 1) * pitch

			lit := level <= v
			if row == .Pitch {
				lit = level >= min(v, zero) && level <= max(v, zero)
			}

			col: u8 = LED_OFF
			if step == playing {
				col = TEXT
			}
			if lit {
				col = colors[1] if level == v else colors[0]
			}

			rico.rectfill(mem, x, y, x + LED_W - 2, y + pitch - 2, col)
			if edge {
				rico.pset(mem, x + 1, y, BRIGHT)
			}
		}
	}

	if inside(ed, g) {
		ed.pointer = .Hand
		step, level := grid_cell(ed, g, pitch, count)
		x := g.x + step * LED_W
		y := g.y + g.h - 2 - (level + 1) * pitch
		rico.rect(mem, x, y, x + LED_W, y + pitch, BRIGHT)
	}
}

@(private)
draw_piano :: proc(ed: ^Editors) {
	mem := ed.mem
	note := int(ed.rom.sfx[ed.sfx].note)

	pressed := -1
	if ed.playing {
		pressed = ed.mem.dsp.chans[0].note
	}

	if inside(ed, PIANO) {
		ed.pointer = .Hand
	}

	if has(ed, .Piano) {
		img := ed.skin[.Piano]
		for o in 0..<OCTAVES {
			rico.blit(mem, img, PIANO.x + o * OCTAVE_W, PIANO.y, 0, 0, OCTAVE_W, PIANO.h)
		}

		if pressed >= 0 {
			o := pressed / 12
			for y in 0..<PIANO.h {
				for x in 0..<OCTAVE_W {
					if piano_key(o * OCTAVE_W + x, y) == pressed {
						rico.blit(mem, img, PIANO.x + o * OCTAVE_W + x, PIANO.y + y, x, PIANO.h + y, 1, 1)
					}
				}
			}
		}
	} else {
		for x in 0..<PIANO.w {
			for y in 0..<PIANO.h {
				key := piano_key(x, y)

				col: u8 = BRIGHT
				if key % 12 in BLACK_NOTES {
					col = INK
				} else if x % 4 == 3 {
					col = DIM
				}
				if key == pressed {
					col = MARK
				}

				rico.pset(mem, PIANO.x + x, PIANO.y + y, col)
			}
		}
	}

	y := PIANO.h - 4
	if note % 12 in BLACK_NOTES {
		y = BLACK_H - 3
	}

	o := note / 12
	for x in 0..<OCTAVE_W {
		if piano_key(o * OCTAVE_W + x, y) == note {
			rico.pset(mem, PIANO.x + o * OCTAVE_W + x + 1, PIANO.y + y, MARK)
			break
		}
	}
}

@(private)
sfx_status :: proc(ed: ^Editors) -> string {
	s := &ed.rom.sfx[ed.sfx]
	m := ed.mouse

	if text, ok := samples_status(ed); ok {
		return text
	}

	for c in Canvas {
		row := canvas_row(ed, c)
		g, pitch := grid_rect(c, row)
		if inside(ed, g) {
			lo, count := row_levels(row)
			step, level := grid_cell(ed, g, pitch, count)
			return fmt.tprintf("step %d   %s %d", step, ROW_NAMES[row], level + lo)
		}
	}

	for i in 0..<rico.MAX_SFX {
		if inside(ed, cell_rect(i)) {
			return fmt.tprintf("sfx %d", i)
		}
	}

	if inside(ed, PIANO) {
		return note_name(piano_key(m.x - PIANO.x, m.y - PIANO.y))
	}

	return fmt.tprintf("sfx %d   %s   spd %d", ed.sfx, note_name(int(s.note)), s.speed)
}