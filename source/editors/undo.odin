package editors

import "rico16:rico"

MAX_ART_UNDO :: 100000

Art_Kind :: enum u8 {
	Pixel, Tile, Pal, Sfx, Slot, Ram, Echo, Flag, Color,
}

Art_Change :: struct {
	kind: Art_Kind,
	group: int,
	slot, i: int,
	old, new: int,
}

Art_Undo :: struct {
	done: [dynamic]Art_Change,
	undone: [dynamic]Art_Change,
	group: int,
}

@(private)
art_destroy :: proc(u: ^Art_Undo) {
	delete(u.done)
	delete(u.undone)
}

@(private)
art_clear :: proc(u: ^Art_Undo) {
	clear(&u.done)
	clear(&u.undone)
}

@(private)
art_begin :: proc(u: ^Art_Undo) {
	u.group += 1
}

@(private)
art_get :: proc(rom: ^rico.Memory, kind: Art_Kind, slot, i: int) -> int {
	switch kind {
	case .Pixel:
		return int(rom.sprites[slot][i])
	case .Tile:
		return int(rom.maps[slot].tiles[i])
	case .Pal:
		return int(rom.sprite_pal[slot])

	case .Sfx:
		bytes := transmute([size_of(rico.Sfx)]u8)rom.sfx[slot]
		return int(bytes[i])
	case .Slot:
		bytes := transmute([size_of(rico.Sample_Slot)]u8)rom.slots[slot]
		return int(bytes[i])
	case .Ram:
		return int(rom.sound_ram[i])
	case .Echo:
		bytes := transmute([size_of(rico.Echo)]u8)rom.echo
		return int(bytes[i])
	case .Flag:
		return int(rom.sprite_flags[slot])
	case .Color:
		return int(rom.palettes[slot][i])
	}

	return 0
}

@(private)
art_put :: proc(rom: ^rico.Memory, kind: Art_Kind, slot, i, v: int) {
	switch kind {
	case .Pixel:
		rom.sprites[slot][i] = u8(v)
	case .Tile:
		rom.maps[slot].tiles[i] = u16(v)
	case .Pal:
		rom.sprite_pal[slot] = u8(v)
	case .Sfx:
		bytes := cast([^]u8)&rom.sfx[slot]
		bytes[i] = u8(v)
	case .Slot:
		bytes := cast([^]u8)&rom.slots[slot]
		bytes[i] = u8(v)
	case .Ram:
		rom.sound_ram[i] = u8(v)
	case .Echo:
		bytes := cast([^]u8)&rom.echo
		bytes[i] = u8(v)
	case .Flag:
		rom.sprite_flags[slot] = u8(v)
	case .Color:
		rom.palettes[slot][i] = u32(v)
	}
}

@(private)
art_set :: proc(ed: ^Editors, u: ^Art_Undo, kind: Art_Kind, slot, i, v: int) {
	old := art_get(ed.rom, kind, slot, i)
	if old == v {
		return
	}

	art_put(ed.rom, kind, slot, i, v)
	append(&u.done, Art_Change{kind, u.group, slot, i, old, v})
	clear(&u.undone)

	if len(u.done) > MAX_ART_UNDO {
		g := u.done[0].group
		n := 0
		for n < len(u.done) && u.done[n].group == g {
			n += 1
		}
		remove_range(&u.done, 0, n)
	}
}

@(private)
art_undo :: proc(ed: ^Editors, u: ^Art_Undo) {
	if len(u.done) == 0 {
		return
	}

	g := u.done[len(u.done) - 1].group
	for len(u.done) > 0 && u.done[len(u.done) - 1].group == g {
		c := pop(&u.done)
		art_put(ed.rom, c.kind, c.slot, c.i, c.old)
		append(&u.undone, c)
	}
}

@(private)
art_redo :: proc(ed: ^Editors, u: ^Art_Undo) {
	if len(u.undone) == 0 {
		return
	}

	g := u.undone[len(u.undone) - 1].group
	for len(u.undone) > 0 && u.undone[len(u.undone) - 1].group == g {
		c := pop(&u.undone)
		art_put(ed.rom, c.kind, c.slot, c.i, c.new)
		append(&u.done, c)
	}
}

@(private)
art_keys :: proc(ed: ^Editors, u: ^Art_Undo, input: Input) {
	switch input.shortcut {
	case 'z':
		if .Shift in input.mods {
			art_redo(ed, u)
		} else {
			art_undo(ed, u)
		}
	case 'y':
		art_redo(ed, u)
	}
}