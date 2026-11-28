package cart

import "core:slice"

MIN_MATCH :: 3
MAX_MATCH :: 0x7f + MIN_MATCH
MAX_LITERALS :: 0x80
WINDOW :: 0xffff
HASH_SIZE :: 1 << 14
MAX_TRIES :: 32

compress :: proc(src: []byte, allocator := context.allocator) -> []byte {
	out := make([dynamic]byte, 0, len(src) / 2 + 16, allocator)

	head := make([]int, HASH_SIZE, context.temp_allocator)
	slice.fill(head, -1)
	prev := make([]int, len(src), context.temp_allocator)

	lit_start := 0
	i := 0

	for i < len(src) {
		best_len, best_off := 0, 0

		if i + MIN_MATCH <= len(src) {
			cand := head[hash3(src, i)]

			for tries := 0; cand >= 0 && i - cand <= WINDOW && tries < MAX_TRIES; tries += 1 {
				n := 0
				for n < MAX_MATCH && i + n < len(src) && src[cand + n] == src[i + n] {
					n += 1
				}

				if n > best_len {
					best_len, best_off = n, i - cand
				}
				cand = prev[cand]
			}
		}

		if best_len < MIN_MATCH {
			remember(src, head, prev, i)
			i += 1
			continue
		}

		literals(&out, src[lit_start:i])
		append(&out, byte(0x80 | (best_len - MIN_MATCH)), byte(best_off), byte(best_off >> 8))

		for _ in 0..<best_len {
			remember(src, head, prev, i)
			i += 1
		}
		lit_start = i
	}

	literals(&out, src[lit_start:])
	return out[:]
}

decompress :: proc(src: []byte, size: int, allocator := context.allocator) -> (out: []byte, ok: bool) {
	buf := make([dynamic]byte, 0, size, allocator)
	i := 0

	for i < len(src) {
		b := src[i]
		i += 1

		if b < 0x80 {
			n := int(b) + 1
			if i + n > len(src) {
				return buf[:], false
			}
			append(&buf, ..src[i:i + n])
			i += n
		} else {
			if i + 2 > len(src) {
				return buf[:], false
			}

			n := int(b & 0x7f) + MIN_MATCH
			off := int(src[i]) | int(src[i + 1]) << 8
			i += 2

			if off == 0 || off > len(buf) {
				return buf[:], false
			}
			for _ in 0..<n {
				append(&buf, buf[len(buf) - off])
			}
		}

		if len(buf) > size {
			return buf[:], false
		}
	}

	return buf[:], len(buf) == size
}

@(private)
hash3 :: proc(src: []byte, i: int) -> int {
	h := u32(src[i]) << 16 | u32(src[i + 1]) << 8 | u32(src[i + 2])
	return int((h * 2654435761) >> 18) & (HASH_SIZE - 1)
}

@(private)
remember :: proc(src: []byte, head, prev: []int, i: int) {
	if i + MIN_MATCH > len(src) {
		return
	}

	h := hash3(src, i)
	prev[i] = head[h]
	head[h] = i
}

@(private)
literals :: proc(out: ^[dynamic]byte, lits: []byte) {
	rest := lits

	for len(rest) > 0 {
		n := min(len(rest), MAX_LITERALS)
		append(out, byte(n - 1))
		append(out, ..rest[:n])
		rest = rest[n:]
	}
}