package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "rico16:cart"
import "rico16:rico"

import_sample :: proc(con: ^Console, file, slot_arg: string) {
	sh := &con.shell

	data, err := os.read_entire_file(file, context.temp_allocator)
	if err != nil {
		shell_print(sh, fmt.tprintf("can't open %s", file), BAD)
		return
	}

	slot := rico.free_slot(con.rom)
	if slot_arg != "" {
		n, ok := strconv.parse_int(slot_arg)
		if !ok || n < 0 || n >= rico.MAX_SLOTS {
			shell_print(sh, fmt.tprintf("slot is 0-%d", rico.MAX_SLOTS - 1), BAD)
			return
		}
		slot = n
	}

	if slot < 0 {
		shell_print(sh, "no free slot, pick one: import <file> <slot>", BAD)
		return
	}

	brr: []byte
	loop := 0
	ok: bool
	name := strings.to_lower(file, context.temp_allocator)

	switch {
	case strings.has_suffix(name, ".brr"):
		brr, loop, ok = cart.read_brr(data, context.temp_allocator)
		if !ok {
			shell_print(sh, fmt.tprintf("%s is not a brr sample", file), BAD)
			return
		}
	case strings.has_suffix(name, ".wav"):
		samples: []i16
		samples, ok = cart.read_wav(data, context.temp_allocator)
		if !ok {
			shell_print(sh, "wav must be pcm 8/16/24 bit or float", BAD)
			return
		}
		brr = rico.brr_encode(samples, -1, context.temp_allocator)
	case:
		shell_print(sh, "import takes a .wav or .brr", BAD)
		return
	}

	addr, added := rico.add_sample(con.rom, brr, slot, loop)
	if !added {
		shell_print(sh, fmt.tprintf("no room: needs %d bytes, %d free", len(brr), rico.SOUND_RAM - addr), BAD)
		return
	}

	shell_print(sh, fmt.tprintf("slot %d: %d bytes at %04x, sound ram %d / %d", slot, len(brr), addr, addr + len(brr), rico.SOUND_RAM), GOOD)
}