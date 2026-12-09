package rico

MAX_SFX :: 64
SFX_STEPS :: 32
SFX_ROWS :: 4
MAX_SPEED :: 8
TICK_RATE :: 60

Row_Loop :: struct {
	start, size: u8,
}

Sfx :: struct {
	vol: [SFX_STEPS]u8,
	arp: [SFX_STEPS]u8,
	pitch: [SFX_STEPS]i8,
	source: [SFX_STEPS]u8,
	loops: [SFX_ROWS]Row_Loop,
	note: u8,
	speed: u8,
	pan: i8,
	adsr: Adsr,
	noise_rate: u8,
	echo: bool,
	arp_down: bool,
	coarse: bool,
}

SFX_DEFAULT :: Sfx {
	vol = {0..<SFX_STEPS = 15},
	note = 57,
	speed = 1,
	adsr = ADSR_DEFAULT,
	noise_rate = NOISE_RATE,
}

Sfx_Channel :: struct {
	on: bool,
	sfx: int,
	note: int,
	vol: int,
	step: int,
	wait: int,
	source: int,
}

reset_sfx :: proc(mem: ^Memory) {
	for &s in mem.sfx {
		s = SFX_DEFAULT
	}
}

sfx_play :: proc(mem: ^Memory, n: int, channel := -1, note := -1, vol := 15) -> int {
	if n < 0 || n >= MAX_SFX || channel >= VOICES {
		return -1
	}

	s := &mem.sfx[n]
	ch := channel if channel >= 0 else pick_voice(mem)

	c := &mem.dsp.chans[ch]
	c^ = {
		sfx = n,
		note = int(s.note) if note < 0 else clamp(note, 0, MAX_NOTE),
		vol = clamp(vol, 0, 15),
		wait = max(int(s.speed), 1),
	}

	sfx_apply(mem, ch, true)
	c.on = true

	return ch
}

sfx_stop :: proc(mem: ^Memory, channel := -1) {
	if channel >= VOICES {
		return
	}

	for &c, i in mem.dsp.chans {
		if channel < 0 || channel == i {
			c.on = false
		}
	}

	key_off(mem, channel)
}

sfx_tick :: proc(mem: ^Memory) {
	for &c, i in mem.dsp.chans {
		if !c.on {
			continue
		}

		c.wait -= 1
		if c.wait > 0 {
			continue
		}

		s := &mem.sfx[c.sfx]
		c.step += 1
		c.wait = max(int(s.speed), 1)

		if c.step >= SFX_STEPS && s.loops[0].size == 0 {
			c.on = false
			if s.vol[SFX_STEPS - 1] == 0 {
				key_off(mem, i)
			}
			continue
		}

		sfx_apply(mem, i, false)
	}
}

row_pos :: proc(loop: Row_Loop, step: int) -> int {
	start := min(int(loop.start), SFX_STEPS - 1)
	size := min(int(loop.size), SFX_STEPS - start)

	if size == 0 || step < start + size {
		return min(step, SFX_STEPS - 1)
	}

	return start + (step - start) % size
}

@(private)
sfx_apply :: proc(mem: ^Memory, ch: int, first: bool) {
	c := &mem.dsp.chans[ch]
	s := &mem.sfx[c.sfx]

	vol := int(s.vol[row_pos(s.loops[0], c.step)])
	arp := int(s.arp[row_pos(s.loops[1], c.step)])
	fine := int(s.pitch[row_pos(s.loops[2], c.step)])
	source := min(int(s.source[row_pos(s.loops[3], c.step)]), NOISE_SLOT)

	if s.arp_down {
		arp = -arp
	}

	if s.coarse {
		fine *= 16
	}

	note := clamp(c.note + arp, 0, MAX_NOTE)
	level := vol * c.vol * 127 / (15 * 15)

	if source == NOISE_SLOT {
		set_noise(mem, int(s.noise_rate))
	}

	if first {
		key_on(mem, ch, source, note, level, int(s.pan), s.adsr, s.echo)
	} else if source != c.source {
		voice_source(mem, ch, source)
	}

	c.source = source
	voice_set(mem, ch, note, fine, level, int(s.pan))
}