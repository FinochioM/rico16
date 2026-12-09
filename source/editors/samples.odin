package editors

import "core:fmt"
import "core:math"
import "rico16:rico"

WAVE_LEN :: 32
WAVE_LEVELS :: 16
WAVE_ROOT :: 71
CURVE_STEP :: 1333
ECHO_CURVE_MS :: 1000
ECHO_MS :: 16

Shape :: enum u8 {
	Square, Saw, Triangle, Sine,
}

SHAPE_NAMES := [Shape]string {
	.Square = "sq",
	.Saw = "saw",
	.Triangle = "tri",
	.Sine = "sin",
}

Field :: enum u8 {
	Attack, Decay, Sustain, Rate,
	Delay, Feedback, Volume, Fir,
	Pan, Noise,
}

FIELD_NAMES := [Field]string {
	.Attack = "atk",
	.Decay = "dec",
	.Sustain = "sus",
	.Rate = "rate",
	.Delay = "dly",
	.Feedback = "fb",
	.Volume = "vol",
	.Fir = "fir",
	.Pan = "pan",
	.Noise = "nz",
}

FIR_NAMES := [rico.Fir]string {
	.Flat = "flat",
	.Soft = "soft",
	.Dark = "dark",
}

SAMPLE_PANEL :: Rect{5, 48, 78, 93}
SAMPLE_VIEW :: Rect{9, 59, 64, 32}
RAM_METER :: Rect{57, 51, 23, 5}
ROOT_DOWN :: Rect{26, 125, 5, rico.LINE_HEIGHT}
ROOT_UP :: Rect{44, 125, 5, rico.LINE_HEIGHT}
LOOP_SWITCH :: Rect{57, 125, 14, rico.LINE_HEIGHT}
INSTRUMENT :: Rect{5, 146, 78, 41}
CURVE :: Rect{9, 148, 48, 16}
ENV_TAB :: Rect{62, 148, 12, rico.LINE_HEIGHT}
ECHO_TAB :: Rect{62, 157, 16, rico.LINE_HEIGHT}

slot_rect :: proc(i: int) -> Rect {
	return {9 + i % 8 * 8, 95 + i / 8 * 7, 7, 6}
}

shape_rect :: proc(s: Shape) -> Rect {
	return {9 + int(s) * 16, 133, 15, rico.LINE_HEIGHT}
}

field_rect :: proc(f: Field) -> Rect {
	if f >= .Pan {
		return {90, 23 + (int(f) - int(Field.Pan)) * 9, 32, rico.LINE_HEIGHT}
	}

	i := int(f)
	if f >= .Delay {
		i -= int(Field.Delay)
	}

	return {8 + i % 2 * 38, 167 + i / 2 * 9, 33, rico.LINE_HEIGHT}
}

field_shown :: proc(ed: ^Editors, f: Field) -> bool {
	switch f {
	case .Attack, .Decay, .Sustain, .Rate:
		return !ed.echo_page
	case .Delay, .Feedback, .Volume, .Fir:
		return ed.echo_page
	case .Pan, .Noise:
		return true
	}

	return false
}

arrow_rect :: proc(f: Field, up: bool) -> Rect {
	r := field_rect(f)
	if up {
		return {r.x + r.w - 2, r.y, 5, r.h}
	}

	return {r.x + r.w - 17, r.y, 5, r.h}
}

field_offset :: proc(f: Field) -> int {
	adsr := int(offset_of(rico.Sfx, adsr))

	switch f {
	case .Attack:
		return adsr + int(offset_of(rico.Adsr, attack))
	case .Decay:
		return adsr + int(offset_of(rico.Adsr, decay))
	case .Sustain:
		return adsr + int(offset_of(rico.Adsr, sustain))
	case .Rate:
		return adsr + int(offset_of(rico.Adsr, sustain_rate))
	case .Pan:
		return int(offset_of(rico.Sfx, pan))
	case .Noise:
		return int(offset_of(rico.Sfx, noise_rate))
	case .Delay:
		return int(offset_of(rico.Echo, delay))
	case .Feedback:
		return int(offset_of(rico.Echo, feedback))
	case .Volume:
		return int(offset_of(rico.Echo, vol))
	case .Fir:
		return int(offset_of(rico.Echo, fir))
	}

	return 0
}

field_value :: proc(ed: ^Editors, f: Field) -> int {
	s := &ed.rom.sfx[ed.sfx]
	e := ed.rom.echo

	switch f {
	case .Attack:
		return int(s.adsr.attack)
	case .Decay:
		return int(s.adsr.decay)
	case .Sustain:
		return int(s.adsr.sustain)
	case .Rate:
		return int(s.adsr.sustain_rate)
	case .Pan:
		return int(s.pan)
	case .Noise:
		return int(s.noise_rate)
	case .Delay:
		return int(e.delay)
	case .Feedback:
		return int(e.feedback)
	case .Volume:
		return int(e.vol)
	case .Fir:
		return int(e.fir)
	}

	return 0
}

field_range :: proc(f: Field) -> (lo, hi, step: int) {
	switch f {
	case .Attack:
		return 0, 15, 1
	case .Decay, .Sustain:
		return 0, 7, 1
	case .Rate, .Noise:
		return 0, 31, 1
	case .Pan:
		return -64, 64, 8
	case .Delay:
		return 0, rico.MAX_DELAY, 1
	case .Feedback, .Volume:
		return 0, 127, 8
	case .Fir:
		return 0, len(rico.Fir) - 1, 1
	}

	return 0, 0, 1
}

current_slot :: proc(ed: ^Editors) -> int {
	return int(ed.rom.sfx[ed.sfx].source[0])
}

import_slot :: proc(ed: ^Editors) -> int {
	if ed.tab != .Sfx {
		return -1
	}

	slot := current_slot(ed)
	if slot >= rico.MAX_SLOTS {
		return -1
	}

	return slot
}

sample_added :: proc(ed: ^Editors, slot: int, use: bool) {
	art_clear(&ed.sfx_undo)

	if use && ed.tab == .Sfx {
		art_begin(&ed.sfx_undo)
		select_slot(ed, slot)
	}
}

@(private)
select_slot :: proc(ed: ^Editors, slot: int) {
	for step in 0..<rico.SFX_STEPS {
		sfx_set(ed, row_offset(.Source) + step, slot)
	}
}

@(private)
ram_set :: proc(ed: ^Editors, addr, v: int) {
	art_set(ed, &ed.sfx_undo, .Ram, 0, addr, v & 0xff)
}

@(private)
slot_set :: proc(ed: ^Editors, slot, at, v: int) {
	art_set(ed, &ed.sfx_undo, .Slot, slot, at, v & 0xff)
}

@(private)
is_wave :: proc(rom: ^rico.Memory, slot: int) -> bool {
	s := rom.slots[slot]
	return s != {} && s.loop == s.start && rico.sample_size(rom, slot) == 2 * rico.BRR_BLOCK
}

@(private)
wave_levels :: proc(rom: ^rico.Memory, slot: int) -> (levels: [WAVE_LEN]u8) {
	samples := rico.decode_sample(rom, slot, context.temp_allocator)

	for &l, i in levels {
		if i < len(samples) {
			l = u8(clamp(int(samples[i]) >> 12 + 8, 0, WAVE_LEVELS - 1))
		}
	}

	return
}

@(private)
wave_brr :: proc(levels: [WAVE_LEN]u8) -> []u8 {
	samples: [WAVE_LEN]i16
	for l, i in levels {
		samples[i] = i16((int(l) - 8) * 4096)
	}

	return rico.brr_encode(samples[:], 0, context.temp_allocator)
}

@(private)
put_wave :: proc(ed: ^Editors, slot: int, levels: [WAVE_LEN]u8) {
	start := int(ed.rom.slots[slot].start)
	for b, i in wave_brr(levels) {
		ram_set(ed, start + i, int(b))
	}
}

@(private)
shape_levels :: proc(shape: Shape) -> (levels: [WAVE_LEN]u8) {
	for &l, i in levels {
		switch shape {
		case .Square:
			l = 15 if i < WAVE_LEN / 2 else 0
		case .Saw:
			l = u8(i / 2)
		case .Triangle:
			l = u8(i if i < WAVE_LEN / 2 else WAVE_LEN - 1 - i)
		case .Sine:
			l = u8(math.round(7.5 + 7.5 * math.sin(f64(i) * math.TAU / WAVE_LEN)))
		}
	}

	return
}

@(private)
new_wave :: proc(ed: ^Editors, shape: Shape) {
	slot := current_slot(ed)
	if slot >= rico.MAX_SLOTS {
		slot = rico.free_slot(ed.rom)
	}

	if slot < 0 {
		set_status(ed, "no free slot")
		return
	}

	levels := shape_levels(shape)

	if is_wave(ed.rom, slot) {
		put_wave(ed, slot, levels)
		return
	}

	if _, ok := rico.replace_sample(ed.rom, wave_brr(levels), slot, 0, WAVE_ROOT); !ok {
		set_status(ed, "sound ram is full")
		return
	}

	sample_added(ed, slot, true)
}

@(private)
samples_update :: proc(ed: ^Editors) {
	m := ed.mouse
	slot := current_slot(ed)
	if pressed_on(ed, ENV_TAB) {
		ed.echo_page = false
	}
	if pressed_on(ed, ECHO_TAB) {
		ed.echo_page = true
	}

	for i in 0..<rico.MAX_SLOTS {
		if pressed_on(ed, slot_rect(i)) {
			select_slot(ed, i)
		}
	}

	for shape in Shape {
		if pressed_on(ed, shape_rect(shape)) {
			new_wave(ed, shape)
		}
	}

	for f in Field {
		if !field_shown(ed, f) {
			continue
		}

		lo, hi, step := field_range(f)
		v := field_value(ed, f)

		if f == .Delay {
			hi = rico.max_delay(ed.rom)
		}

		if pressed_on(ed, arrow_rect(f, false)) {
			field_set(ed, f, clamp(v - step, lo, max(hi, v)))
		}
		if pressed_on(ed, arrow_rect(f, true)) {
			if v >= hi && f == .Delay && v < rico.MAX_DELAY {
				set_status(ed, "sound ram is full")
			}
			field_set(ed, f, clamp(v + step, lo, max(hi, v)))
		}
	}

	if slot >= rico.MAX_SLOTS || ed.rom.slots[slot] == {} {
		return
	}

	sl := ed.rom.slots[slot]
	start := int(sl.start)
	size := rico.sample_size(ed.rom, slot)
	last := start + size - rico.BRR_BLOCK
	root := int(offset_of(rico.Sample_Slot, root))

	if pressed_on(ed, ROOT_DOWN) {
		slot_set(ed, slot, root, max(int(sl.root) - 1, 0))
	}
	if pressed_on(ed, ROOT_UP) {
		slot_set(ed, slot, root, min(int(sl.root) + 1, rico.MAX_NOTE))
	}
	if pressed_on(ed, LOOP_SWITCH) {
		ram_set(ed, last, int(ed.rom.sound_ram[last] ~ 2))
	}

	v := SAMPLE_VIEW
	if !(.Left in m.buttons) || !inside(ed, v) {
		return
	}

	if is_wave(ed.rom, slot) {
		levels := wave_levels(ed.rom, slot)
		x := clamp((m.x - v.x) / 2, 0, WAVE_LEN - 1)
		levels[x] = u8(clamp(WAVE_LEVELS - 1 - (m.y - v.y) / 2, 0, WAVE_LEVELS - 1))
		put_wave(ed, slot, levels)
	} else if clicked(ed, .Left) {
		blocks := size / rico.BRR_BLOCK
		block := clamp((m.x - v.x) * blocks / v.w, 0, blocks - 1)
		loop := start + block * rico.BRR_BLOCK
		at := int(offset_of(rico.Sample_Slot, loop))

		slot_set(ed, slot, at, loop & 0xff)
		slot_set(ed, slot, at + 1, loop >> 8)
		ram_set(ed, last, int(ed.rom.sound_ram[last] | 2))
	}
}

@(private)
draw_samples_of :: proc(ed: ^Editors, slot: int, r: Rect, col: u8) {
	samples := rico.decode_sample(ed.rom, slot, context.temp_allocator)
	n := len(samples)
	if n == 0 {
		return
	}

	for x in 0..<r.w {
		a := x * n / r.w
		b := max((x + 1) * n / r.w, a + 1)

		lo, hi := 32767, -32768
		for i in a..<b {
			lo = min(lo, int(samples[i]))
			hi = max(hi, int(samples[i]))
		}

		y0 := r.y + (32767 - hi) * r.h / 65536
		y1 := r.y + (32767 - lo) * r.h / 65536
		rico.line(ed.mem, r.x + x, y0, r.x + x, y1, col)
	}
}

@(private)
samples_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	slot := current_slot(ed)

	inset(ed, SAMPLE_PANEL)
	rico.print(mem, "slot", SAMPLE_PANEL.x + 3, SAMPLE_PANEL.y + 2, DIM)
	if slot < rico.MAX_SLOTS {
		rico.print(mem, fmt.tprintf("%02d", slot), SAMPLE_PANEL.x + 19, SAMPLE_PANEL.y + 2, ON)
	} else {
		rico.print(mem, "nz", SAMPLE_PANEL.x + 19, SAMPLE_PANEL.y + 2, ON)
	}

	draw_meter(ed)

	v := SAMPLE_VIEW
	rico.rect(mem, v.x - 1, v.y - 1, v.x + v.w, v.y + v.h, LED_OFF)

	playing := -1
	if ed.playing {
		playing = ed.mem.dsp.chans[0].source
	}

	for i in 0..<rico.MAX_SLOTS {
		r := slot_rect(i)
		bg: u8 = LED_OFF
		col: u8 = TEXT
		if inside(ed, r) {
			ed.pointer = .Hand
			bg = DIM
		}
		if i == slot {
			col = ON
		}
		if i == playing {
			col = MARK
		}

		rico.rectfill(mem, r.x, r.y, r.x + r.w - 1, r.y + r.h - 1, bg)
		if ed.rom.slots[i] != {} {
			draw_samples_of(ed, i, r, col)
		}
	}

	for shape in Shape {
		r := shape_rect(shape)
		if cell(ed, .Shapes, int(shape), 1 if inside(ed, r) else 0, r) {
			if inside(ed, r) {
				ed.pointer = .Hand
			}
			continue
		}

		tw := rico.text_width(mem, SHAPE_NAMES[shape])
		text_button(ed, {r.x + (r.w - tw) / 2, r.y, tw, r.h}, SHAPE_NAMES[shape], false)
	}

	if slot >= rico.MAX_SLOTS {
		tw := rico.text_width(mem, "noise")
		rico.print(mem, "noise", v.x + (v.w - tw) / 2, v.y + (v.h - rico.LINE_HEIGHT) / 2, DIM)
	} else if ed.rom.slots[slot] != {} {
		draw_slot(ed, slot)
	}

	draw_instrument(ed)
}

@(private)
draw_slot :: proc(ed: ^Editors, slot: int) {
	mem := ed.mem
	v := SAMPLE_VIEW
	sl := ed.rom.slots[slot]
	start := int(sl.start)
	size := rico.sample_size(ed.rom, slot)
	looped := ed.rom.sound_ram[start + size - rico.BRR_BLOCK] & 2 != 0
	colors := LED_COLORS[.Source]

	rico.print(mem, "root", v.x, ROOT_DOWN.y, DIM)
	text_button(ed, ROOT_DOWN, "<", false)
	text_button(ed, ROOT_UP, ">", false)
	rico.print(mem, note_name(int(sl.root)), ROOT_DOWN.x + 5, ROOT_DOWN.y, TEXT)
	text_button(ed, LOOP_SWITCH, "loop", looped)

	if is_wave(ed.rom, slot) {
		levels := wave_levels(ed.rom, slot)
		for l, i in levels {
			x := v.x + i * 2
			y := v.y + (WAVE_LEVELS - 1 - int(l)) * 2
			rico.rectfill(mem, x, y, x + 1, y + 1, colors[0])
		}

		if inside(ed, v) {
			ed.pointer = .Hand
			x := v.x + clamp((ed.mouse.x - v.x) / 2, 0, WAVE_LEN - 1) * 2
			y := v.y + clamp((ed.mouse.y - v.y) / 2, 0, WAVE_LEVELS - 1) * 2
			rico.rect(mem, x - 1, y - 1, x + 2, y + 2, BRIGHT)
		}
		return
	}

	draw_samples_of(ed, slot, v, colors[0])

	if inside(ed, v) {
		ed.pointer = .Hand
	}

	if looped {
		blocks := size / rico.BRR_BLOCK
		x := v.x + (int(sl.loop) - start) / rico.BRR_BLOCK * v.w / blocks
		for y := v.y; y < v.y + v.h; y += 2 {
			rico.pset(mem, x, y, BRIGHT)
		}
	}
}

draw_meter :: proc(ed: ^Editors) {
	mem := ed.mem
	r := RAM_METER
	used := rico.samples_size(ed.rom)

	if has(ed, .Meter) {
		img := ed.skin[.Meter]
		h := img.h / 2
		w := (used * img.w + rico.SOUND_RAM - 1) / rico.SOUND_RAM
		rico.blit(mem, img, r.x, r.y, 0, 0, img.w, h)
		rico.blit(mem, img, r.x, r.y, 0, h, w, h)
		draw_echo_part(ed)
		return
	}

	w := (used * r.w + rico.SOUND_RAM - 1) / rico.SOUND_RAM
	rico.rectfill(mem, r.x, r.y, r.x + r.w - 1, r.y + r.h - 1, LED_OFF)
	if w > 0 {
		rico.rectfill(mem, r.x, r.y, r.x + w - 1, r.y + r.h - 1, ON)
	}

	draw_echo_part(ed)
}

@(private)
draw_echo_part :: proc(ed: ^Editors) {
	r := RAM_METER
	size := rico.echo_size(ed.rom.echo)
	if size == 0 {
		return
	}

	w := (size * r.w + rico.SOUND_RAM - 1) / rico.SOUND_RAM
	rico.rectfill(ed.mem, r.x + r.w - w, r.y, r.x + r.w - 1, r.y + r.h - 1, LED_COLORS[.Pitch][0])
}

@(private)
draw_instrument :: proc(ed: ^Editors) {
	mem := ed.mem
	c := CURVE

	inset(ed, INSTRUMENT)
	rico.rect(mem, c.x - 1, c.y - 1, c.x + c.w, c.y + c.h, LED_OFF)

	text_button(ed, ENV_TAB, "env", !ed.echo_page)
	text_button(ed, ECHO_TAB, "echo", ed.echo_page)

	if ed.echo_page {
		draw_echo_curve(ed)
	} else {
		draw_env_curve(ed)
	}

	for f in Field {
		if !field_shown(ed, f) {
			continue
		}

		r := field_rect(f)
		up := arrow_rect(f, true)
		value := fmt.tprintf("%d", field_value(ed, f))

		rico.print(mem, FIELD_NAMES[f], r.x, r.y, DIM)
		text_button(ed, arrow_rect(f, false), "<", false)
		text_button(ed, up, ">", false)
		rico.print(mem, value, up.x - 2 - rico.text_width(mem, value), r.y, TEXT)
	}
}

@(private)
draw_echo_curve :: proc(ed: ^Editors) {
	e := ed.rom.echo
	c := CURVE
	colors := LED_COLORS[.Pitch]
	bottom := c.y + c.h - 1

	if e.delay == 0 {
		return
	}

	step := int(e.delay) * ECHO_MS
	amp := f64(e.vol) / 128

	for t := step; t < ECHO_CURVE_MS; t += step {
		h := int(amp * f64(c.h))
		if h == 0 {
			break
		}

		x := c.x + t * c.w / ECHO_CURVE_MS
		rico.line(ed.mem, x, bottom, x, bottom - h + 1, colors[0])
		rico.pset(ed.mem, x, bottom - h + 1, colors[1])
		amp *= f64(e.feedback) / 128
	}
}

@(private)
draw_env_curve :: proc(ed: ^Editors) {
	mem := ed.mem
	s := &ed.rom.sfx[ed.sfx]
	c := CURVE
	colors := LED_COLORS[.Vol]

	points: [CURVE.w]int
	rico.adsr_curve(s.adsr, points[:], CURVE_STEP)

	for p, x in points {
		h := p * c.h / (rico.ENV_MAX + 1)
		if h == 0 {
			continue
		}

		bottom := c.y + c.h - 1
		rico.line(mem, c.x + x, bottom, c.x + x, bottom - h + 1, colors[0])
		rico.pset(mem, c.x + x, bottom - h + 1, colors[1])
	}
}

@(private)
slot_info :: proc(ed: ^Editors, slot: int) -> string {
	sl := ed.rom.slots[slot]
	if sl == {} {
		return fmt.tprintf("slot %d   empty", slot)
	}

	start := int(sl.start)
	size := rico.sample_size(ed.rom, slot)
	if ed.rom.sound_ram[start + size - rico.BRR_BLOCK] & 2 == 0 {
		return fmt.tprintf("slot %d   %d bytes   no loop", slot, size)
	}

	return fmt.tprintf("slot %d   %d bytes   loop %d", slot, size, (int(sl.loop) - start) / rico.BRR_BLOCK)
}

@(private)
samples_status :: proc(ed: ^Editors) -> (string, bool) {
	m := ed.mouse
	slot := current_slot(ed)

	if inside(ed, RAM_METER) {
		used := rico.samples_size(ed.rom)
		echo := rico.echo_size(ed.rom.echo)
		return fmt.tprintf("sound ram %d / %d   echo %d", used + echo, rico.SOUND_RAM, echo), true
	}

	for i in 0..<rico.MAX_SLOTS {
		if inside(ed, slot_rect(i)) {
			return slot_info(ed, i), true
		}
	}

	if inside(ed, SAMPLE_VIEW) && slot < rico.MAX_SLOTS {
		if is_wave(ed.rom, slot) {
			x := clamp((m.x - SAMPLE_VIEW.x) / 2, 0, WAVE_LEN - 1)
			y := clamp(WAVE_LEVELS - 1 - (m.y - SAMPLE_VIEW.y) / 2, 0, WAVE_LEVELS - 1)
			return fmt.tprintf("x %d y %d", x, y), true
		}
		return slot_info(ed, slot), true
	}

	for f in Field {
		if !field_shown(ed, f) || !inside(ed, field_rect(f)) {
			continue
		}

		v := field_value(ed, f)
		#partial switch f {
		case .Delay:
			return fmt.tprintf("dly %d   %d ms   %d bytes", v, v * ECHO_MS, v * rico.ECHO_STEP), true
		case .Fir:
			return fmt.tprintf("fir %s", FIR_NAMES[rico.Fir(v)]), true
		}
		return fmt.tprintf("%s %d", FIELD_NAMES[f], v), true
	}

	return "", false
}

@(private)
field_set :: proc(ed: ^Editors, f: Field, v: int) {
	if f >= .Delay && f <= .Fir {
		art_set(ed, &ed.sfx_undo, .Echo, 0, field_offset(f), v)
		return
	}

	sfx_set(ed, field_offset(f), v)
}