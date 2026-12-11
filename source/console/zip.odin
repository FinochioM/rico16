package main

import "core:hash"

Zip :: struct {
	data: [dynamic]byte,
	dir: [dynamic]byte,
	count: int,
}

zip_u16 :: proc(out: ^[dynamic]byte, v: int) {
	append(out, u8(v), u8(v >> 8))
}

zip_u32 :: proc(out: ^[dynamic]byte, v: u32) {
	append(out, u8(v), u8(v >> 8), u8(v >> 16), u8(v >> 24))
}

zip_add :: proc(z: ^Zip, name: string, data: []byte, exe: bool) {
	crc := hash.crc32(data)
	offset := u32(len(z.data))
	size := u32(len(data))
	mode: u32 = 0o100755 if exe else 0o100644

	zip_u32(&z.data, 0x04034b50)
	zip_u16(&z.data, 20)
	zip_u16(&z.data, 0)
	zip_u16(&z.data, 0)
	zip_u16(&z.data, 0)
	zip_u16(&z.data, 0x21)
	zip_u32(&z.data, crc)
	zip_u32(&z.data, size)
	zip_u32(&z.data, size)
	zip_u16(&z.data, len(name))
	zip_u16(&z.data, 0)
	append(&z.data, name)
	append(&z.data, ..data)

	zip_u32(&z.dir, 0x02014b50)
	zip_u16(&z.dir, 3 << 8 | 20)
	zip_u16(&z.dir, 20)
	zip_u16(&z.dir, 0)
	zip_u16(&z.dir, 0)
	zip_u16(&z.dir, 0)
	zip_u16(&z.dir, 0x21)
	zip_u32(&z.dir, crc)
	zip_u32(&z.dir, size)
	zip_u32(&z.dir, size)
	zip_u16(&z.dir, len(name))
	zip_u16(&z.dir, 0)
	zip_u16(&z.dir, 0)
	zip_u16(&z.dir, 0)
	zip_u16(&z.dir, 0)
	zip_u32(&z.dir, mode << 16)
	zip_u32(&z.dir, offset)
	append(&z.dir, name)

	z.count += 1
}

zip_bytes :: proc(z: ^Zip) -> []byte {
	start := u32(len(z.data))
	size := u32(len(z.dir))

	append(&z.data, ..z.dir[:])
	zip_u32(&z.data, 0x06054b50)
	zip_u16(&z.data, 0)
	zip_u16(&z.data, 0)
	zip_u16(&z.data, z.count)
	zip_u16(&z.data, z.count)
	zip_u32(&z.data, size)
	zip_u32(&z.data, start)
	zip_u16(&z.data, 0)

	return z.data[:]
}