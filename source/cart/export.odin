package cart

EXE_MAGIC :: "R16X"

bundle :: proc(exe, png: []byte, allocator := context.allocator) -> []byte {
	out := make([dynamic]byte, 0, len(exe) + len(png) + 8, allocator)
	append(&out, ..exe)
	append(&out, ..png)
	put_u32(&out, u32(len(png)), false)
	append(&out, EXE_MAGIC)

	return out[:]
}

unbundle :: proc(data: []byte) -> (png: []byte, ok: bool) {
	n := len(data)
	if n < 8 || string(data[n - 4:]) != EXE_MAGIC {
		return
	}

	size := int(get_u32(data[n - 8:]))
	if size > n - 8 {
		return
	}

	return data[n - 8 - size:][:size], true
}