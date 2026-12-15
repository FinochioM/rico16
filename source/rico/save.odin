package rico

import "core:slice"

SAVE_SLOTS :: 256

Save :: struct {
	data: [SAVE_SLOTS]f32,
	dirty: bool,
}

dset :: proc(mem: ^Memory, i: int, v: f32) {
	if i < 0 || i >= SAVE_SLOTS {
		return
	}

	mem.save.data[i] = v
	mem.save.dirty = true
}

dget :: proc(mem: ^Memory, i: int) -> f32 {
	if i < 0 || i >= SAVE_SLOTS {
		return 0
	}

	return mem.save.data[i]
}

save_bytes :: proc(mem: ^Memory) -> []byte {
	return slice.to_bytes(mem.save.data[:])
}

load_save :: proc(mem: ^Memory, data: []byte) {
	mem.save = {}
	n := min(len(data), size_of(mem.save.data))
	copy(slice.to_bytes(mem.save.data[:]), data[:n])
}