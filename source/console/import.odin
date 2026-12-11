package main

import "core:fmt"
import "core:strconv"
import "core:strings"
import "rico16:cart"
import "rico16:editors"
import "rico16:rico"

import_file :: proc(rom: ^rico.Memory, file: string, slot_arg: int) -> (msg: string, slot: int, ok: bool) {
	_, name := path_split(file)

	data, read := file_read(file)
	if !read {
		return fmt.tprintf("can't open %s", name), -1, false
	}

	slot = slot_arg
	if slot < 0 {
		slot = rico.free_slot(rom)
	}
	if slot < 0 {
		return "no free slot, pick one: import <file> <slot>", -1, false
	}

	brr: []byte
	loop := 0
	lower := strings.to_lower(file, context.temp_allocator)

	switch {
	case strings.has_suffix(lower, ".brr"):
		brr, loop, ok = cart.read_brr(data, context.temp_allocator)
		if !ok {
			return fmt.tprintf("%s is not a brr sample", name), -1, false
		}
	case strings.has_suffix(lower, ".wav"):
		samples: []i16
		samples, ok = cart.read_wav(data, context.temp_allocator)
		if !ok {
			return "wav must be pcm 8/16/24 bit or float", -1, false
		}
		brr = rico.brr_encode(samples, -1, context.temp_allocator)
	case:
		return "import takes a .wav or .brr", -1, false
	}

	used, added := rico.replace_sample(rom, brr, slot, loop)
	if !added {
		return fmt.tprintf("no room: needs %d bytes, %d free", len(brr), rico.echo_start(rom) - used), -1, false
	}

	return fmt.tprintf("slot %d: %d bytes, sound ram %d / %d", slot, len(brr), rico.samples_size(rom), rico.SOUND_RAM), slot, true
}

import_sample :: proc(con: ^Console, file, slot_arg: string) {
	sh := &con.shell

	slot := -1
	if slot_arg != "" {
		n, ok := strconv.parse_int(slot_arg)
		if !ok || n < 0 || n >= rico.MAX_SLOTS {
			shell_print(sh, fmt.tprintf("slot is 0-%d", rico.MAX_SLOTS - 1), BAD)
			return
		}
		slot = n
	}

	msg, _, ok := import_file(con.rom, file, slot)
	shell_print(sh, msg, GOOD if ok else BAD)

	if ok {
		editors.sample_added(&con.ed, slot, false)
	}
}

drop_file :: proc(con: ^Console, path: string) {
	if con.state != .Shell && con.state != .Editor {
		return
	}

	if is_cart(path) {
		load_rom(con, keep_dropped(path))
		status_from_shell(con)
		return
	}

	#partial switch con.state {
	case .Shell:
		import_sample(con, path, "")
	case .Editor:
		msg, slot, ok := import_file(con.rom, path, editors.import_slot(&con.ed))
		editors.set_status(&con.ed, msg, GOOD if ok else BAD)

		if ok {
			editors.sample_added(&con.ed, slot, true)
		}
	}
}