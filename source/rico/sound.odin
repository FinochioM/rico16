package rico

import "core:math"

SAMPLE_RATE :: 32000
VOICES :: 8
SOUND_RAM :: 64 * 1024
MAX_SLOTS :: 32
NOISE_SLOT :: MAX_SLOTS
BRR_BLOCK :: 9
PITCH_ONE :: 0x1000
MAX_PITCH :: 0x3fff	
MAX_NOTE :: 95
ENV_MAX :: 0x7ff
NOISE_RATE :: 28
GAUSS_WIDTH :: 1.25

RATE_PERIOD := [32]int {
	0, 2048, 1536, 1280, 1024, 768, 640, 512,
	384, 320, 256, 192, 160, 128, 96, 80,
	64, 48, 40, 32, 24, 20, 16, 12,
	10, 8, 6, 5, 4, 3, 2, 1,
}

Sample_Slot :: struct {
	start, loop: u16,
	root: u8,
}

Adsr :: struct {
	attack, decay, sustain, sustain_rate: u8,
}

ADSR_DEFAULT :: Adsr{attack = 14, decay = 7, sustain = 7, sustain_rate = 0}

Env_Mode :: enum u8 {
	Release, Attack, Decay, Sustain,
}

Voice :: struct {
	slot: int,
	noise: bool,
	addr: int,
	block: [16]i32,
	block_pos: int,
	block_loop, block_end: bool,
	p1, p2: i32,
	hist: [4]i32,
	counter: int,
	pitch: int,
	vol_l, vol_r: int,
	adsr: Adsr,
	env: int,
	env_mode: Env_Mode,
	env_tick: int,
	echo: bool,
}

Dsp :: struct {
	voices: [VOICES]Voice,
	noise: i32,
	noise_rate: int,
	noise_tick: int,

	chans: [VOICES]Sfx_Channel,
	tick: int,

	echo_pos: int,
	echo_at: int,
	echo_hist: [FIR_LEN][2]i32,
}

@(private)
gauss: [256][4]i32

@(init, private)
make_gauss :: proc "contextless" () {
	for i in 0..<256 {
		f := f64(i) / 256
		d := [4]f64{1 + f, f, 1 - f, 2 - f}

		w: [4]f64
		sum := 0.0
		for k in 0..<4 {
			w[k] = math.exp(-d[k] * d[k] * GAUSS_WIDTH)
			sum += w[k]
		}

		total: i32
		for k in 0..<4 {
			gauss[i][k] = i32(w[k] / sum * 2048)
			total += gauss[i][k]
		}

		gauss[i][1 if i < 128 else 2] += 2048 - total
	}
}

reset_sound :: proc(mem: ^Memory) {
	mem.sound_ram = {}
	mem.slots = {}
	mem.echo = ECHO_DEFAULT
	reset_sfx(mem)
	sound_stop(mem)
}

sound_stop :: proc(mem: ^Memory) {
	mem.dsp = {noise = 0x4000, noise_rate = NOISE_RATE}

	for &b in mem.sound_ram[echo_start(mem):] {
		b = 0
	}
}

set_slot :: proc(mem: ^Memory, n, start, loop: int, root := 57) {
	if n < 0 || n >= MAX_SLOTS {
		return
	}

	mem.slots[n] = {
		start = u16(clamp(start, 0, SOUND_RAM - 1)),
		loop = u16(clamp(loop, 0, SOUND_RAM - 1)),
		root = u8(clamp(root, 0, MAX_NOTE)),
	}
}

set_noise :: proc(mem: ^Memory, rate: int) {
	mem.dsp.noise_rate = clamp(rate, 0, 31)
}

note_pitch :: proc(note, root: int, fine := 0) -> int {
	p := f64(PITCH_ONE) * math.pow(2, f64(note - root) / 12 + f64(fine) / 192)
	return clamp(int(p), 0, MAX_PITCH)
}

voice_on :: proc(v: ^Voice) -> bool {
	return v.env_mode != .Release || v.env > 0
}

pick_voice :: proc(mem: ^Memory) -> int {
	best := 0

	for &v, i in mem.dsp.voices {
		if !voice_on(&v) {
			return i
		}

		b := &mem.dsp.voices[best]
		v_off := v.env_mode == .Release
		b_off := b.env_mode == .Release

		if v_off && !b_off {
			best = i
		} else if v_off == b_off && v.env < b.env {
			best = i
		}
	}

	return best
}

key_on :: proc(mem: ^Memory, voice, slot, note: int, vol := 127, pan := 0, adsr := ADSR_DEFAULT, echo := false) -> int {
	if voice >= VOICES || slot < 0 || slot > NOISE_SLOT {
		return -1
	}

	n := voice
	if n < 0 {
		n = pick_voice(mem)
	}
	mem.dsp.chans[n].on = false

	v := &mem.dsp.voices[n]
	v^ = {}
	v.slot = slot
	v.noise = slot == NOISE_SLOT
	v.echo = echo

	if !v.noise {
		s := mem.slots[slot]
		v.addr = int(s.start)
		v.pitch = note_pitch(note, int(s.root))
		decode_block(mem, v)
	}

	set_volume(v, vol, pan)

	v.adsr = adsr
	v.env_mode = .Attack

	return n
}

key_off :: proc(mem: ^Memory, voice := -1) {
	if voice >= VOICES {
		return
	}

	if voice >= 0 {
		mem.dsp.voices[voice].env_mode = .Release
		return
	}

	for &v in mem.dsp.voices {
		v.env_mode = .Release
	}
}

decode_block :: proc(mem: ^Memory, v: ^Voice) {
	header := mem.sound_ram[v.addr & 0xffff]
	shift := uint(header >> 4)
	filter := (header >> 2) & 3

	v.block_loop = header & 2 != 0
	v.block_end = header & 1 != 0

	for i in 0..<16 {
		b := mem.sound_ram[(v.addr + 1 + i / 2) & 0xffff]
		nib := i32(b >> 4) if i % 2 == 0 else i32(b & 15)
		if nib >= 8 {
			nib -= 16
		}

		s := brr_predict(nib, shift, filter, v.p1, v.p2)

		v.block[i] = s
		v.p2 = v.p1
		v.p1 = s
	}

	v.addr += BRR_BLOCK
	v.block_pos = 0
}

@(private)
next_sample :: proc(mem: ^Memory, v: ^Voice) -> i32 {
	if v.block_pos >= 16 {
		if v.block_end {
			v.addr = int(mem.slots[v.slot].loop)

			if !v.block_loop {
				v.env = 0
				v.env_mode = .Release
				return 0
			}
		}

		decode_block(mem, v)
	}

	s := v.block[v.block_pos]
	v.block_pos += 1
	return s
}

@(private)
rate_tick :: proc(tick: ^int, rate: int) -> bool {
	if rate <= 0 {
		return false
	}

	tick^ += 1
	if tick^ < RATE_PERIOD[rate] {
		return false
	}

	tick^ = 0
	return true
}

@(private)
step_env :: proc(v: ^Voice) {
	switch v.env_mode {
	case .Release:
		v.env = max(v.env - 8, 0)
	case .Attack:
		rate := int(v.adsr.attack) * 2 + 1
		if rate_tick(&v.env_tick, rate) {
			v.env += 1024 if rate == 31 else 32
			if v.env >= ENV_MAX {
				v.env = ENV_MAX
				v.env_mode = .Decay
				v.env_tick = 0
			}
		}
	case .Decay:
		if rate_tick(&v.env_tick, int(v.adsr.decay) * 2 + 16) {
			v.env -= ((v.env - 1) >> 8) + 1
			if v.env >> 8 == int(v.adsr.sustain) {
				v.env_mode = .Sustain
				v.env_tick = 0
			}
		}
	case .Sustain:
		if rate_tick(&v.env_tick, int(v.adsr.sustain_rate)) {
			v.env -= ((v.env - 1) >> 8) + 1
		}
	}
}

@(private)
step_noise :: proc(d: ^Dsp) {
	if rate_tick(&d.noise_tick, d.noise_rate) {
		feedback := (d.noise << 13) ~ (d.noise << 14)
		d.noise = (feedback & 0x4000) ~ (d.noise >> 1)
	}
}

@(private)
voice_sample :: proc(mem: ^Memory, v: ^Voice) -> (l, r: i32) {
	if !voice_on(v) {
		return
	}

	step_env(v)

	s: i32
	if v.noise {
		s = i32(i16(mem.dsp.noise << 1))
	} else {
		g := gauss[(v.counter >> 4) & 0xff]
		s = (g[0] * v.hist[0] + g[1] * v.hist[1] + g[2] * v.hist[2] + g[3] * v.hist[3]) >> 11
		s = clamp(s, -32768, 32767)

		v.counter += v.pitch
		for v.counter >= PITCH_ONE {
			v.counter -= PITCH_ONE
			v.hist[0] = v.hist[1]
			v.hist[1] = v.hist[2]
			v.hist[2] = v.hist[3]
			v.hist[3] = next_sample(mem, v)
		}
	}

	out := (s * i32(v.env)) >> 11
	l = (out * i32(v.vol_l)) >> 7
	r = (out * i32(v.vol_r)) >> 7
	return
}

mix :: proc(mem: ^Memory, out: []f32) {
	for i := 0; i + 1 < len(out); i += 2 {
		mem.dsp.tick += TICK_RATE
		if mem.dsp.tick >= SAMPLE_RATE {
			mem.dsp.tick -= SAMPLE_RATE
			sfx_tick(mem)
		}
		step_noise(&mem.dsp)

		l, r, el, er: i32
		for &v in mem.dsp.voices {
			vl, vr := voice_sample(mem, &v)
			l += vl
			r += vr
			if v.echo {
				el += vl
				er += vr
			}
		}

		fl, fr := echo_step(mem, el, er)
		l += fl
		r += fr

		out[i] = f32(clamp(l, -32768, 32767)) / 32768
		out[i + 1] = f32(clamp(r, -32768, 32767)) / 32768
	}
}

sound_poke :: proc(mem: ^Memory, addr, value: int) {
	if addr < 0 || addr >= SOUND_RAM {
		return
	}

	mem.sound_ram[addr] = u8(value & 0xff)
}

sound_peek :: proc(mem: ^Memory, addr: int) -> u8 {
	if addr < 0 || addr >= SOUND_RAM {
		return 0
	}

	return mem.sound_ram[addr]
}

set_volume :: proc(v: ^Voice, vol, pan: int) {
	level := clamp(vol, 0, 127)
	p := clamp(pan, -64, 64)
	v.vol_l = level * min(64, 64 - p) / 64
	v.vol_r = level * min(64, 64 + p) / 64
}

voice_set :: proc(mem: ^Memory, n, note, fine, vol, pan: int) {
	v := &mem.dsp.voices[n]
	if !v.noise {
		v.pitch = note_pitch(note, int(mem.slots[v.slot].root), fine)
	}

	set_volume(v, vol, pan)
}

voice_source :: proc(mem: ^Memory, n, slot: int) {
	v := &mem.dsp.voices[n]
	v.slot = slot
	v.noise = slot == NOISE_SLOT

	if !v.noise {
		v.addr = int(mem.slots[slot].start)
		v.p1 = 0
		v.p2 = 0
		decode_block(mem, v)
	}
}

adsr_curve :: proc(adsr: Adsr, out: []int, step: int) {
	v := Voice {
		adsr = adsr,
		env_mode = .Attack,
	}

	for &p in out {
		for _ in 0..<step {
			step_env(&v)
		}
		p = v.env
	}
}