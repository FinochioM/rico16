package editors

import "core:fmt"
import "rico16:rico"

SFX_PREV :: Rect{4, 10, 11, 9}
SFX_NEXT :: Rect{45, 10, 11, 9}
SPEED_DOWN :: Rect{62, 10, 11, 9}
SPEED_UP :: Rect{109, 10, 11, 9}
LOOP_START_DOWN :: Rect{126, 10, 11, 9}
LOOP_START_UP :: Rect{159, 10, 11, 9}
LOOP_END_DOWN :: Rect{174, 10, 11, 9}
LOOP_END_UP :: Rect{207, 10, 11, 9}
SFX_PLAY :: Rect{224, 10, 29, 9}

NOTE_W :: 8
PITCH_AREA :: Rect{0, 20, rico.SFX_NOTES * NOTE_W, rico.MAX_PITCH + 1}
VOL_STEP_H :: 3
VOL_AREA :: Rect{0, 119, rico.SFX_NOTES * NOTE_W, 8 * VOL_STEP_H}
WAVE_ROW :: Rect{0, 146, rico.SFX_NOTES * NOTE_W, 8}
FX_ROW :: Rect{0, 156, rico.SFX_NOTES * NOTE_W, 8}

WAVE_NAMES := [rico.Wave]string{.Sine = "sin", .Triangle = "tri", .Saw = "saw", .Square = "sqr", .Pulse = "pul", .Thin = "thn", .Organ = "org", .Noise = "noi"}
FX_NAMES := [rico.Effect]string{.None = "-", .Slide = "sld", .Vibrato = "vib", .Drop = "drp", .Fade_In = "fin", .Fade_Out = "fout", .Arp_Fast = "arpf", .Arp_Slow = "arps"}
WAVE_COLORS := [rico.Wave]u8{.Sine = 9, .Triangle = 8, .Saw = 14, .Square = 12, .Pulse = 11, .Thin = 15, .Organ = 6, .Noise = 3}
DIGITS := [8]string{"0", "1", "2", "3", "4", "5", "6", "7"}

wave_button :: proc(i: int) -> Rect {
	return {4 + i * 31, 168, 29, 9}
}

fx_button :: proc(i: int) -> Rect {
	return {4 + i * 31, 180, 29, 9}
}

@(private)
note_at :: proc(ed: ^Editors) -> int {
	return clamp(ed.mouse.x / NOTE_W, 0, rico.SFX_NOTES - 1)
}

@(private)
sfx_update :: proc(ed: ^Editors, input: Input) {
	k := input.keys
	m := ed.mouse

	if pressed_on(ed, SFX_PREV) || .Left in k {
		ed.sfx = max(ed.sfx - 1, 0)
	}
	if pressed_on(ed, SFX_NEXT) || .Right in k {
		ed.sfx = min(ed.sfx + 1, rico.MAX_SFX - 1)
	}

	s := &ed.rom.sfx[ed.sfx]

	if pressed_on(ed, SPEED_DOWN) {s.speed = u8(max(int(s.speed) - 1, 1))}
	if pressed_on(ed, SPEED_UP) {s.speed = u8(min(int(s.speed) + 1, 255))}
	if pressed_on(ed, LOOP_START_DOWN) {s.loop_start = u8(max(int(s.loop_start) - 1, 0))}
	if pressed_on(ed, LOOP_START_UP) {s.loop_start = u8(min(int(s.loop_start) + 1, rico.SFX_NOTES))}
	if pressed_on(ed, LOOP_END_DOWN) {s.loop_end = u8(max(int(s.loop_end) - 1, 0))}
	if pressed_on(ed, LOOP_END_UP) {s.loop_end = u8(min(int(s.loop_end) + 1, rico.SFX_NOTES))}

	if pressed_on(ed, SFX_PLAY) || input.typed == " " {
		if ed.mem.channels[0].sfx >= 0 {
			stop_sound(ed)
		} else {
			rico.sfx(ed.mem, ed.sfx, 0)
		}
	}

	n := &s.notes[note_at(ed)]

	if inside(ed, PITCH_AREA) {
		if .Left in m.buttons {
			n.pitch = u8(clamp(PITCH_AREA.y + PITCH_AREA.h - 1 - m.y, 0, rico.MAX_PITCH))
			n.wave = ed.wave
			n.fx = ed.fx
			if n.vol == 0 {
				n.vol = 5
			}
		} else if .Right in m.buttons {
			n.vol = 0
		}
	}

	if .Left in m.buttons && inside(ed, VOL_AREA) {
		n.vol = u8(clamp((VOL_AREA.y + VOL_AREA.h - 1 - m.y) / VOL_STEP_H, 0, 7))
	}

	if .Left in m.buttons && inside(ed, WAVE_ROW) {
		n.wave = ed.wave
	}

	if .Left in m.buttons && inside(ed, FX_ROW) {
		n.fx = ed.fx
	}

	for w in rico.Wave {
		if pressed_on(ed, wave_button(int(w))) {
			ed.wave = w
		}
	}

	for f in rico.Effect {
		if pressed_on(ed, fx_button(int(f))) {
			ed.fx = f
		}
	}
}

@(private)
stepper :: proc(ed: ^Editors, down, up: Rect, label: string) {
	button(ed, down, "-", false, .Icons, int(Icon.Minus))
	button(ed, up, "+", false, .Icons, int(Icon.Plus))

	tw := rico.text_width(ed.mem, label)
	rico.print(ed.mem, label, (down.x + down.w + up.x) / 2 - tw / 2, down.y + 1, TEXT)
}

@(private)
sfx_draw :: proc(ed: ^Editors) {
	mem := ed.mem
	s := &ed.rom.sfx[ed.sfx]
	playing := ed.mem.channels[0].sfx == ed.sfx

	stepper(ed, SFX_PREV, SFX_NEXT, fmt.tprintf("sfx %d", ed.sfx))
	stepper(ed, SPEED_DOWN, SPEED_UP, fmt.tprintf("spd %d", s.speed))
	stepper(ed, LOOP_START_DOWN, LOOP_START_UP, fmt.tprintf("ls %d", s.loop_start))
	stepper(ed, LOOP_END_DOWN, LOOP_END_UP, fmt.tprintf("le %d", s.loop_end))
	button(ed, SFX_PLAY, "stop" if playing else "play", playing, .Icons, int(Icon.Stop if playing else Icon.Play))

	pitch_bottom := PITCH_AREA.y + PITCH_AREA.h - 1
	vol_bottom := VOL_AREA.y + VOL_AREA.h - 1

	for i in 0..<rico.SFX_NOTES {
		x := i * NOTE_W
		n := s.notes[i]

		bg: u8 = 0 if i / 8 % 2 == 0 else BG
		rico.rectfill(mem, x, PITCH_AREA.y, x + NOTE_W - 1, pitch_bottom, bg)
		rico.rectfill(mem, x, VOL_AREA.y, x + NOTE_W - 1, vol_bottom, bg)

		if n.vol > 0 {
			rico.rectfill(mem, x + 1, pitch_bottom - int(n.pitch), x + NOTE_W - 2, pitch_bottom, WAVE_COLORS[n.wave])
			rico.rectfill(mem, x + 1, vol_bottom - int(n.vol) * VOL_STEP_H + 1, x + NOTE_W - 2, vol_bottom, TEXT)
		}

		rico.print(mem, DIGITS[int(n.wave)], x + 2, WAVE_ROW.y + 1, WAVE_COLORS[n.wave] if n.vol > 0 else DIM)
		rico.print(mem, DIGITS[int(n.fx)], x + 2, FX_ROW.y + 1, TEXT if n.vol > 0 else DIM)
	}

	if s.loop_end > s.loop_start {
		x0 := int(s.loop_start) * NOTE_W
		x1 := int(s.loop_end) * NOTE_W - 1
		rico.line(mem, x0, PITCH_AREA.y, x0, pitch_bottom, BRIGHT)
		rico.line(mem, x1, PITCH_AREA.y, x1, pitch_bottom, BRIGHT)
	}

	if playing {
		x := ed.mem.channels[0].note * NOTE_W
		rico.rect(mem, x, PITCH_AREA.y, x + NOTE_W - 1, pitch_bottom, ACCENT)
	}

	for w in rico.Wave {
		button(ed, wave_button(int(w)), WAVE_NAMES[w], w == ed.wave, .Waves, int(w))
	}

	for f in rico.Effect {
		button(ed, fx_button(int(f)), FX_NAMES[f], f == ed.fx, .Fx, int(f))
	}
}