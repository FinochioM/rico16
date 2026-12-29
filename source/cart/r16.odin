package cart

import "core:fmt"
import "core:slice"
import "core:strconv"
import "core:strings"
import "rico16:rico"

HEADER :: "rico16 cart 2"
HEADER_V1 :: "rico16 cart 1"
HEADER_V3 :: "rico16 cart 3"
SRAM_LINE :: 64

SHEET_W :: rico.SHEET_COLS * rico.SPRITE_SIZE
SHEET_H :: rico.MAX_SPRITES / rico.SHEET_COLS * rico.SPRITE_SIZE
SHEET_ROWS :: rico.MAX_SPRITES / rico.SHEET_COLS

SECTIONS := [?]string {
	"__lua__", "__fennel__", "__pal__", "__gfx__", "__sprpal__",
	"__map0__", "__map1__", "__map2__", "__map3__",
	"__sfx__", "__music__", "__sram__", "__samples__",
	"__echo__", "__flags__",
}

clear :: proc(mem: ^rico.Memory) {
	rico.reset_palettes(mem)
	rico.pal_reset(mem)
	mem.sprites = {}
	mem.sprite_pal = {}
	mem.sprite_flags = {}

	rico.reset_maps(mem)
	rico.reset_sound(mem)
	rico.camera(mem, 0, 0)
}

write :: proc(mem: ^rico.Memory, code: string, allocator := context.allocator, sram := true) -> string {
	sb := strings.builder_make(allocator)

	wide := has_tile_looks(mem)
	fmt.sbprintf(&sb, "%s\nmode %d\n", HEADER_V3 if wide else HEADER, int(mem.mode))

	strings.write_string(&sb, "__fennel__\n" if mem.lang == .Fennel else "__lua__\n")
	strings.write_string(&sb, code)

	if code != "" && !strings.has_suffix(code, "\n") {
		strings.write_byte(&sb, '\n')
	}

	write_pal(&sb, mem)
	write_gfx(&sb, mem)
	write_sprpal(&sb, mem)
	write_flags(&sb, mem)
	write_maps(&sb, mem, 4 if wide else 3)
	if sram {
		write_sram(&sb, mem)
	}
	write_samples(&sb, mem)
	write_sfx(&sb, mem)
	write_echo(&sb, mem)

	return strings.to_string(sb)
}

read :: proc(mem: ^rico.Memory, text: string, allocator := context.allocator) -> (code: string, ok: bool) {
	rest := text

	header, _ := strings.split_lines_iterator(&rest)
	header = strings.trim_space(header)
	if header != HEADER && header != HEADER_V1 && header != HEADER_V3 {
		return
	}
	v1 := header == HEADER_V1
	digits := 4 if header == HEADER_V3 else 3


	clear(mem)
	mem.mode = .Standard
	mem.lang = .Lua

	code_sb := strings.builder_make(allocator)
	section := ""
	row := 0

	for line in strings.split_lines_iterator(&rest) {
		if slice.contains(SECTIONS[:], line) {
			section = line
			row = 0

			if line == "__fennel__" {
				mem.lang = .Fennel
			}
			continue
		}

		switch section {
			case "":
				read_header(mem, line)
			case "__lua__", "__fennel__":
				strings.write_string(&code_sb, line)
				strings.write_byte(&code_sb, '\n')
			case "__pal__":
				read_pal(mem, line, row)
			case "__gfx__":
				read_gfx(mem, line, row)
			case "__sprpal__":
				read_sprpal(mem, line, row)
			case "__map0__", "__map1__", "__map2__", "__map3__":
				read_map(mem, int(section[5] - '0'), line, row, digits)
			case "__sram__":
				read_sram(mem, line, row)
			case "__samples__":
				read_sample(mem, line, row)
			case "__sfx__":
				if !v1 {
					read_sfx(mem, line)
				}
			case "__echo__":
				read_echo(mem, line)
			case "__flags__":
				read_flags(mem, line, row)
			}

		row += 1
	}

	return strings.to_string(code_sb), true
}

HEX := "0123456789abcdef"

@(private)
hex :: proc(sb: ^strings.Builder, v, digits: int) {
	for i := digits - 1; i >= 0; i -= 1 {
		strings.write_byte(sb, HEX[(v >> uint(i * 4)) & 15])
	}
}

@(private)
unhex :: proc(s: string, at, digits: int) -> int {
	v := 0

	for i in at..<at + digits {
		d:= 0
		if i < len(s) {
			switch ch := s[i]; ch {
				case '0'..='9':
					d = int(ch - '0')
				case 'a'..='f':
					d = int(ch - 'a') + 10
				case 'A'..='F':
					d = int(ch - 'A') + 10
			}
		}

		v = v << 4 | d
	}

	return v
}

@(private)
read_header :: proc(mem: ^rico.Memory, line: string) {
	if !strings.has_prefix(line, "mode ") {
		return
	}

	if v, ok := strconv.parse_int(strings.trim_space(line[5:])); ok && v >= 0 && v < len(rico.Mode) {
		mem.mode = rico.Mode(v)
	}
}

@(private)
write_pal :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	last := -1

	for p, i in mem.palettes {
		if p != rico.RICO_PALETTE {
			last = i
		}
	}

	if last < 0 {
		return
	}

	strings.write_string(sb, "__pal__\n")
	for p in mem.palettes[:last + 1] {
		for c in p {
			hex(sb, int(c), 6)
		}

		strings.write_byte(sb, '\n')
	}
}

@(private)
read_pal :: proc(mem: ^rico.Memory, line:string, row:int) {
	if row >= len(mem.palettes) {
		return
	}

	for c in 0..<min(len(line) / 6, 16) {
		mem.palettes[row][c] = rico.snap15(u32(unhex(line, c * 6, 6)))	
	}
}

@(private)
write_gfx :: proc (sb:^strings.Builder, mem: ^rico.Memory) {
	last := -1

	for y in 0..<SHEET_H {
		for x in 0..<SHEET_W {
			if rico.sget(mem, x, y) != 0 {
				last = y
				break
			}
		}
	}

	if last < 0 {
		return
	}

	strings.write_string(sb, "__gfx__\n")

	for y in 0..=last {
		for x in 0..<SHEET_W {
			hex(sb, int(rico.sget(mem, x, y)), 1)
		}

		strings.write_byte(sb, '\n')
	}
}

@(private)
read_gfx :: proc(mem: ^rico.Memory, line:string, row: int) {
	for x in 0..<min(len(line), SHEET_W) {
		rico.sset(mem, x, row, u8(unhex(line, x, 1)))
	}
}

@(private)
write_sprpal :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	last := -1

	for p, n in mem.sprite_pal {
		if p != 0 {
			last = n / rico.SHEET_COLS
		}
	}

	if last < 0 {
		return
	}

	strings.write_string(sb, "__sprpal__\n")
	for row in 0..=last {
		for col in 0..<rico.SHEET_COLS {
			hex(sb, int(mem.sprite_pal[row * rico.SHEET_COLS + col]), 1)
		}

		strings.write_byte(sb, '\n')
	}
}

@(private)
read_sprpal :: proc(mem: ^rico.Memory, line: string, row: int) {
	if row >= SHEET_ROWS {
		return
	}

	for col in 0..<min(len(line), rico.SHEET_COLS) {
		rico.sprpal(mem, row * rico.SHEET_COLS + col, u8(unhex(line, col, 1)))
	}
}

@(private)
write_maps :: proc(sb: ^strings.Builder, mem: ^rico.Memory, digits: int) {
	for &m, layer in mem.maps {
		last := -1
		for y in 0..<m.h {
			for x in 0..<m.w {
				if m.tiles[y * rico.MAP_SIZE + x] != 0 {
					last = y
					break
				}
			}
		}

		if last < 0 && m.w == rico.MAP_SIZE && m.h == rico.MAP_SIZE {
			continue
		}

		fmt.sbprintf(sb, "__map%d__\n%d %d\n", layer, m.w, m.h)
		for y in 0..=last {
			for x in 0..<m.w {
				hex(sb, int(m.tiles[y * rico.MAP_SIZE + x]), digits)
			}
			strings.write_byte(sb, '\n')
		}
	}
}

@(private)
read_map :: proc(mem: ^rico.Memory, layer: int, line: string, row, digits: int) {
	if row == 0 {
		size := strings.fields(line, context.temp_allocator)
		if len(size) == 2 {
			w, _ := strconv.parse_int(size[0])
			h, _ := strconv.parse_int(size[1])
			rico.map_size(mem, layer, w, h)
		}
		return
	}

	m := &mem.maps[layer]
	if row > m.h {
		return
	}

	for x in 0..<min(len(line) / digits, m.w) {
		t := u16(unhex(line, x * digits, digits))
		if digits == 3 {
			t &= rico.TILE_SPRITE
		}
		m.tiles[(row - 1) * rico.MAP_SIZE + x] = t
	}
}

@(private)
write_sram :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	last := -1

	for b, i in mem.sound_ram {
		if b != 0 {
			last = i
		}
	}

	if last < 0 {
		return
	}

	strings.write_string(sb, "__sram__\n")
	for start := 0; start <= last; start += SRAM_LINE {
		for b in mem.sound_ram[start:min(start + SRAM_LINE, last + 1)] {
			hex(sb, int(b), 2)
		}

		strings.write_byte(sb, '\n')
	}
}

@(private)
read_sram :: proc(mem: ^rico.Memory, line: string, row: int) {
	for i in 0..<len(line) / 2 {
		addr := row * SRAM_LINE + i
		if addr >= rico.SOUND_RAM {
			return
		}

		mem.sound_ram[addr] = u8(unhex(line, i * 2, 2))
	}
}

@(private)
write_samples :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	last := -1

	for s, i in mem.slots {
		if s != {} {
			last = i
		}
	}

	if last < 0 {
		return
	}

	strings.write_string(sb, "__samples__\n")
	for s in mem.slots[:last + 1] {
		hex(sb, int(s.start), 4)
		strings.write_byte(sb, ' ')
		hex(sb, int(s.loop), 4)
		strings.write_byte(sb, ' ')
		hex(sb, int(s.root), 2)
		strings.write_byte(sb, '\n')
	}
}

@(private)
read_sample :: proc(mem: ^rico.Memory, line: string, row: int) {
	f := strings.fields(line, context.temp_allocator)
	if len(f) < 3 {
		return
	}

	rico.set_slot(mem, row, unhex(f[0], 0, 4), unhex(f[1], 0, 4), unhex(f[2], 0, 2))
}

@(private)
write_sfx :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	wrote := false

	for &s, n in mem.sfx {
		if s == rico.SFX_DEFAULT {
			continue
		}

		if !wrote {
			strings.write_string(sb, "__sfx__\n")
			wrote = true
		}

		flags := 0
		if s.echo {
			flags |= 1
		}
		if s.arp_down {
			flags |= 2
		}
		if s.coarse {
			flags |= 4
		}

		hex(sb, n, 2)
		strings.write_byte(sb, ' ')
		hex(sb, int(s.note), 2)
		hex(sb, int(s.speed), 1)
		hex(sb, int(s.pan) + 64, 2)
		hex(sb, flags, 1)
		strings.write_byte(sb, ' ')
		hex(sb, int(s.adsr.attack), 1)
		hex(sb, int(s.adsr.decay), 1)
		hex(sb, int(s.adsr.sustain), 1)
		hex(sb, int(s.adsr.sustain_rate), 2)
		hex(sb, int(s.noise_rate), 2)
		strings.write_byte(sb, ' ')

		for l in s.loops {
			hex(sb, int(l.start), 2)
			hex(sb, int(l.size), 2)
		}

		strings.write_byte(sb, ' ')
		for v in s.vol {
			hex(sb, int(v), 1)
		}

		strings.write_byte(sb, ' ')
		for v in s.arp {
			hex(sb, int(v), 1)
		}

		strings.write_byte(sb, ' ')
		for v in s.pitch {
			hex(sb, int(v) + 8, 1)
		}

		strings.write_byte(sb, ' ')
		for v in s.source {
			hex(sb, int(v), 2)
		}

		strings.write_byte(sb, '\n')
	}
}

@(private)
read_sfx :: proc(mem: ^rico.Memory, line: string) {
	f := strings.fields(line, context.temp_allocator)
	if len(f) < 8 {
		return
	}

	n := unhex(f[0], 0, 2)
	if n >= rico.MAX_SFX {
		return
	}

	s := &mem.sfx[n]
	s.note = u8(min(unhex(f[1], 0, 2), rico.MAX_NOTE))
	s.speed = u8(clamp(unhex(f[1], 2, 1), 1, rico.MAX_SPEED))
	s.pan = i8(clamp(unhex(f[1], 3, 2) - 64, -64, 64))

	flags := unhex(f[1], 5, 1)
	s.echo = flags & 1 != 0
	s.arp_down = flags & 2 != 0
	s.coarse = flags & 4 != 0

	s.adsr.attack = u8(unhex(f[2], 0, 1))
	s.adsr.decay = u8(unhex(f[2], 1, 1) & 7)
	s.adsr.sustain = u8(unhex(f[2], 2, 1) & 7)
	s.adsr.sustain_rate = u8(unhex(f[2], 3, 2) & 31)
	s.noise_rate = u8(unhex(f[2], 5, 2) & 31)

	for &l, i in s.loops {
		l.start = u8(min(unhex(f[3], i * 4, 2), rico.SFX_STEPS - 1))
		l.size = u8(min(unhex(f[3], i * 4 + 2, 2), rico.SFX_STEPS))
	}

	for i in 0..<rico.SFX_STEPS {
		s.vol[i] = u8(unhex(f[4], i, 1))
		s.arp[i] = u8(unhex(f[5], i, 1))
		s.pitch[i] = i8(unhex(f[6], i, 1) - 8)
		s.source[i] = u8(min(unhex(f[7], i * 2, 2), rico.NOISE_SLOT))
	}
}

@(private)
write_echo :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	e := mem.echo
	if e == rico.ECHO_DEFAULT {
		return
	}

	strings.write_string(sb, "__echo__\n")
	hex(sb, int(e.delay), 1)
	hex(sb, int(e.feedback), 2)
	hex(sb, int(e.vol), 2)
	hex(sb, int(e.fir), 1)
	strings.write_byte(sb, '\n')
}

@(private)
read_echo :: proc(mem: ^rico.Memory, line: string) {
	if len(line) < 6 {
		return
	}

	mem.echo = {
		delay = u8(unhex(line, 0, 1)),
		feedback = u8(min(unhex(line, 1, 2), 127)),
		vol = u8(min(unhex(line, 3, 2), 127)),
		fir = rico.Fir(min(unhex(line, 5, 1), len(rico.Fir) - 1)),
	}
}

@(private)
write_flags :: proc(sb: ^strings.Builder, mem: ^rico.Memory) {
	last := -1

	for f, n in mem.sprite_flags {
		if f != 0 {
			last = n / rico.SHEET_COLS
		}
	}

	if last < 0 {
		return
	}

	strings.write_string(sb, "__flags__\n")
	for row in 0..=last {
		for col in 0..<rico.SHEET_COLS {
			hex(sb, int(mem.sprite_flags[row * rico.SHEET_COLS + col]), 2)
		}

		strings.write_byte(sb, '\n')
	}
}

@(private)
read_flags :: proc(mem: ^rico.Memory, line: string, row: int) {
	if row >= SHEET_ROWS {
		return
	}

	for col in 0..<min(len(line) / 2, rico.SHEET_COLS) {
		rico.fset(mem, row * rico.SHEET_COLS + col, u8(unhex(line, col * 2, 2)))
	}
}

@(private)
has_tile_looks :: proc(mem: ^rico.Memory) -> bool {
	for &m in mem.maps {
		for t in m.tiles {
			if t > rico.TILE_SPRITE {
				return true
			}
		}
	}
	return false
}