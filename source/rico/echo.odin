package rico

ECHO_STEP :: 2048
MAX_DELAY :: 15
FIR_LEN :: 8

Fir :: enum u8 {
	Flat, Soft, Dark,
}

FIR_COEFS := [Fir][FIR_LEN]i32 {
	.Flat = {127, 0, 0, 0, 0, 0, 0, 0},
	.Soft = {-1, 8, 23, 36, 36, 23, 8, -1},
	.Dark = {16, 16, 16, 16, 16, 16, 16, 16},
}

Echo :: struct {
	delay: u8,
	feedback: u8,
	vol: u8,
	fir: Fir,
}

ECHO_DEFAULT :: Echo{feedback = 48, vol = 48, fir = .Soft}

echo_size :: proc(e: Echo) -> int {
	return int(e.delay) * ECHO_STEP
}

echo_start :: proc(mem: ^Memory) -> int {
	return SOUND_RAM - echo_size(mem.echo)
}

max_delay :: proc(mem: ^Memory) -> int {
	top := 0

	for s in mem.slots {
		if s != {} {
			top = max(top, sample_end(mem, int(s.start)))
		}
	}

	return min((SOUND_RAM - top) / ECHO_STEP, MAX_DELAY)
}

set_echo :: proc(mem: ^Memory, delay, feedback, vol, fir: int) {
	d := clamp(delay, 0, max_delay(mem))

	if d != int(mem.echo.delay) {
		for &b in mem.sound_ram[SOUND_RAM - d * ECHO_STEP:] {
			b = 0
		}
		mem.dsp.echo_pos = 0
	}

	mem.echo = {
		delay = u8(d),
		feedback = u8(clamp(feedback, 0, 127)),
		vol = u8(clamp(vol, 0, 127)),
		fir = Fir(clamp(fir, 0, len(Fir) - 1)),
	}
}

sound_sync :: proc(dst, src: ^Memory) {
	top := echo_start(src)
	copy(dst.sound_ram[:top], src.sound_ram[:top])

	dst.slots = src.slots
	dst.sfx = src.sfx
	dst.echo = src.echo
}

@(private)
ram_word :: proc(mem: ^Memory, addr: int) -> i32 {
	return i32(i16(u16(mem.sound_ram[addr]) | u16(mem.sound_ram[addr + 1]) << 8))
}

@(private)
put_word :: proc(mem: ^Memory, addr: int, v: i32) {
	mem.sound_ram[addr] = u8(v & 0xff)
	mem.sound_ram[addr + 1] = u8((v >> 8) & 0xff)
}

@(private)
echo_step :: proc(mem: ^Memory, in_l, in_r: i32) -> (l, r: i32) {
	e := mem.echo
	d := &mem.dsp
	size := echo_size(e)
	if size == 0 {
		return
	}

	if d.echo_pos >= size {
		d.echo_pos = 0
	}
	addr := SOUND_RAM - size + d.echo_pos

	d.echo_at = (d.echo_at + 1) % FIR_LEN
	d.echo_hist[d.echo_at] = {ram_word(mem, addr) >> 1, ram_word(mem, addr + 2) >> 1}

	coefs := FIR_COEFS[e.fir]
	fl, fr: i32
	for k in 0..<FIR_LEN {
		h := d.echo_hist[(d.echo_at + 1 + k) % FIR_LEN]
		fl += (h[0] * coefs[k]) >> 6
		fr += (h[1] * coefs[k]) >> 6
	}
	fl = clamp(fl, -32768, 32767)
	fr = clamp(fr, -32768, 32767)

	fb := i32(e.feedback)
	put_word(mem, addr, clamp(in_l + (fl * fb) >> 7, -32768, 32767) & ~i32(1))
	put_word(mem, addr + 2, clamp(in_r + (fr * fb) >> 7, -32768, 32767) & ~i32(1))

	d.echo_pos += 4

	vol := i32(e.vol)
	return (fl * vol) >> 7, (fr * vol) >> 7
}