package rico

import "core:math"

BRR_SAMPLES :: 16
MAX_SHIFT :: 12

brr_predict :: proc(nib: i32, shift: uint, filter: u8, p1, p2: i32) -> i32 {
	s: i32
	if shift <= MAX_SHIFT {
		s = (nib << shift) >> 1
	} else {
		s = -2048 if nib < 0 else 0
	}

	q := p2 >> 1

	switch filter {
	case 1:
		s += p1 >> 1
		s += -p1 >> 5
	case 2:
		s += p1
		s -= q
		s += q >> 4
		s += (p1 * -3) >> 6
	case 3:
		s += p1
		s -= q
		s += (p1 * -13) >> 7
		s += (q * 3) >> 4
	}

	s = clamp(s, -32768, 32767)
	return i32(i16(s << 1))
}

brr_encode :: proc(samples: []i16, loop := -1, allocator := context.allocator) -> []u8 {
	blocks := max((len(samples) + BRR_SAMPLES - 1) / BRR_SAMPLES, 1)
	loop_block := loop / BRR_SAMPLES if loop >= 0 else -1

	out := make([]u8, blocks * BRR_BLOCK, allocator)
	p1, p2: i32

	for b in 0..<blocks {
		target: [BRR_SAMPLES]i32
		for i in 0..<BRR_SAMPLES {
			at := b * BRR_SAMPLES + i
			if at < len(samples) {
				target[i] = i32(samples[at])
			}
		}

		filters := 1 if b == 0 || b == loop_block else 4

		best_err := max(i64)
		best_shift: uint
		best_filter: u8
		best_nibs: [BRR_SAMPLES]i32
		best_p1, best_p2: i32

		for f in 0..<filters {
			for shift in uint(0)..=MAX_SHIFT {
				q1, q2 := p1, p2
				nibs: [BRR_SAMPLES]i32
				err: i64

				for i in 0..<BRR_SAMPLES {
					base := brr_predict(0, shift, u8(f), q1, q2)
					nib := i32(clamp(math.round(f64(target[i] - base) / f64(i32(1) << shift)), -8, 7))

					s := brr_predict(nib, shift, u8(f), q1, q2)
					d := i64(s - target[i])
					err += d * d

					nibs[i] = nib
					q2 = q1
					q1 = s
				}

				if err < best_err {
					best_err = err
					best_shift = shift
					best_filter = u8(f)
					best_nibs = nibs
					best_p1 = q1
					best_p2 = q2
				}
			}
		}

		header := u8(best_shift) << 4 | best_filter << 2
		if b == blocks - 1 {
			header |= 1
			if loop_block >= 0 {
				header |= 2
			}
		}

		o := out[b * BRR_BLOCK:]
		o[0] = header
		for i := 0; i < BRR_SAMPLES; i += 2 {
			o[1 + i / 2] = u8(best_nibs[i] & 15) << 4 | u8(best_nibs[i + 1] & 15)
		}

		p1 = best_p1
		p2 = best_p2
	}

	return out
}

sample_end :: proc(mem: ^Memory, start: int) -> int {
	addr := start

	for addr + BRR_BLOCK <= SOUND_RAM {
		block := mem.sound_ram[addr:][:BRR_BLOCK]
		addr += BRR_BLOCK

		if block[0] & 1 != 0 {
			return addr
		}

		empty := true
		for b in block {
			if b != 0 {
				empty = false
			}
		}

		if empty {
			return addr
		}
	}

	return addr
}

sound_used :: proc(mem: ^Memory) -> int {
	top := 0

	for b, i in mem.sound_ram {
		if b != 0 {
			top = i + 1
		}
	}

	return top
}

free_slot :: proc(mem: ^Memory) -> int {
	for s, i in mem.slots {
		if s == {} {
			return i
		}
	}

	return -1
}

add_sample :: proc(mem: ^Memory, brr: []u8, slot: int, loop := 0, root := 57) -> (addr: int, ok: bool) {
	addr = sound_used(mem)

	for s in mem.slots {
		if s != {} {
			addr = max(addr, sample_end(mem, int(s.start)))
		}
	}

	if slot < 0 || slot >= MAX_SLOTS || addr + len(brr) > echo_start(mem) {
		return addr, false
	}

	copy(mem.sound_ram[addr:], brr)
	set_slot(mem, slot, addr, addr + loop, root)

	return addr, true
}

sample_size :: proc(mem: ^Memory, slot: int) -> int {
	s := mem.slots[slot]
	if s == {} {
		return 0
	}

	return sample_end(mem, int(s.start)) - int(s.start)
}

decode_sample :: proc(mem: ^Memory, slot: int, allocator := context.allocator) -> []i16 {
	start := int(mem.slots[slot].start)
	size := sample_size(mem, slot)

	out := make([]i16, size / BRR_BLOCK * BRR_SAMPLES, allocator)
	p1, p2: i32
	n := 0

	for addr := start; addr + BRR_BLOCK <= start + size; addr += BRR_BLOCK {
		header := mem.sound_ram[addr]
		shift := uint(header >> 4)
		filter := (header >> 2) & 3

		for i in 0..<BRR_SAMPLES {
			b := mem.sound_ram[addr + 1 + i / 2]
			nib := i32(b >> 4) if i % 2 == 0 else i32(b & 15)
			if nib >= 8 {
				nib -= 16
			}

			v := brr_predict(nib, shift, filter, p1, p2)
			out[n] = i16(v)
			n += 1
			p2 = p1
			p1 = v
		}
	}

	return out
}

samples_size :: proc(mem: ^Memory) -> int {
	total := 0

	for s, i in mem.slots {
		if s == {} {
			continue
		}

		shared := false
		for j in 0..<i {
			if mem.slots[j] != {} && mem.slots[j].start == s.start {
				shared = true
			}
		}

		if !shared {
			total += sample_size(mem, i)
		}
	}

	return total
}

sound_compact :: proc(mem: ^Memory) {
	old := mem.slots
	done: [MAX_SLOTS]bool
	at := 0

	for {
		next := -1
		for s, i in old {
			if s != {} && !done[i] && (next < 0 || s.start < old[next].start) {
				next = i
			}
		}

		if next < 0 {
			break
		}

		start := int(old[next].start)
		size := sample_end(mem, start) - start
		copy(mem.sound_ram[at:], mem.sound_ram[start:start + size])

		for s, i in old {
			if s != {} && s.start == old[next].start {
				loop := clamp(at + int(s.loop) - start, 0, SOUND_RAM - 1)
				mem.slots[i] = {start = u16(at), loop = u16(loop), root = s.root}
				done[i] = true
			}
		}

		at += size
	}

	for &b in mem.sound_ram[at:] {
		b = 0
	}
}

replace_sample :: proc(mem: ^Memory, brr: []u8, slot: int, loop := 0, root := 57) -> (addr: int, ok: bool) {
	if slot < 0 || slot >= MAX_SLOTS {
		return
	}

	old := mem.slots[slot]
	mem.slots[slot] = {}

	used := samples_size(mem)
	if used + len(brr) > echo_start(mem) {
		mem.slots[slot] = old
		return used, false
	}

	sound_compact(mem)
	return add_sample(mem, brr, slot, loop, root)
}