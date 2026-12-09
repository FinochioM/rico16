package cart

import "core:math"
import "rico16:rico"

read_wav :: proc(data: []byte, allocator := context.allocator) -> (samples: []i16, ok: bool) {
	if len(data) < 12 || string(data[:4]) != "RIFF" || string(data[8:12]) != "WAVE" {
		return
	}

	format, channels, rate, bits: int
	pcm: []byte

	at := 12
	for at + 8 <= len(data) {
		id := string(data[at:at + 4])
		size := int(get_u32(data[at + 4:]))
		body := data[at + 8:][:min(size, len(data) - at - 8)]

		switch id {
		case "fmt ":
			if len(body) < 16 {
				return
			}
			format = get_u16(body)
			channels = get_u16(body[2:])
			rate = int(get_u32(body[4:]))
			bits = get_u16(body[14:])
			if format == 0xfffe && len(body) >= 26 {
				format = get_u16(body[24:])
			}
		case "data":
			pcm = body
		}

		at += 8 + size + size % 2
	}

	width := bits / 8
	if channels < 1 || rate < 1 || pcm == nil {
		return
	}

	switch {
	case format == 1 && (bits == 8 || bits == 16 || bits == 24):
	case format == 3 && bits == 32:
	case:
		return
	}

	frames := len(pcm) / (width * channels)
	if frames == 0 {
		return
	}

	mono := make([]f64, frames, context.temp_allocator)

	for f in 0..<frames {
		sum := 0.0
		for c in 0..<channels {
			p := pcm[(f * channels + c) * width:]
			switch {
			case format == 3:
				sum += f64(transmute(f32)get_u32(p))
			case bits == 8:
				sum += (f64(p[0]) - 128) / 128
			case bits == 16:
				sum += f64(i16(get_u16(p))) / 32768
			case bits == 24:
				sum += f64(i32(u32(p[0]) << 8 | u32(p[1]) << 16 | u32(p[2]) << 24) >> 8) / 8388608
			}
		}
		mono[f] = sum / f64(channels)
	}

	count := frames * rico.SAMPLE_RATE / rate
	samples = make([]i16, count, allocator)

	for &s, i in samples {
		pos := f64(i) * f64(rate) / rico.SAMPLE_RATE
		i0 := min(int(pos), frames - 1)
		i1 := min(i0 + 1, frames - 1)
		t := pos - f64(i0)
		v := mono[i0] * (1 - t) + mono[i1] * t
		s = i16(clamp(math.round(v * 32767), -32768, 32767))
	}

	return samples, true
}

read_brr :: proc(data: []byte, allocator := context.allocator) -> (brr: []byte, loop: int, ok: bool) {
	body := data
	if len(data) % rico.BRR_BLOCK == 2 {
		loop = get_u16(data)
		body = data[2:]
	}

	if len(body) == 0 || len(body) % rico.BRR_BLOCK != 0 || loop % rico.BRR_BLOCK != 0 || loop >= len(body) {
		return
	}

	brr = make([]byte, len(body), allocator)
	copy(brr, body)
	brr[len(brr) - rico.BRR_BLOCK] |= 1

	return brr, loop, true
}

@(private)
get_u16 :: proc(b: []byte) -> int {
	return int(b[0]) | int(b[1]) << 8
}