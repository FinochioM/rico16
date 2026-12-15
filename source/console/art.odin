package main

import "core:log"
import "core:strings"
import "rico16:rico"
import "rico16:cart"

art_paths :: proc(path: string) -> (sheet, pals: string) {
	base := strings.trim_suffix(strings.trim_suffix(path, ".lua"), ".fnl")
	sheet = strings.concatenate({base, ".png"}, context.temp_allocator)
	pals = strings.concatenate({base, ".pal.png"}, context.temp_allocator)

	return
}

load_art :: proc(mem: ^rico.Memory, path: string) {
	sheet, pals := art_paths(path)

	cart.clear(mem)

	if data, ok := file_read(pals); ok {
		if rico.load_palettes(mem, data) {
			log.infof("palettes from %s", pals)
		} else {
			log.errorf("%s: not a palette png (16 px wide)", pals)
		}
	}

	if data, ok := file_read(sheet); ok {
		if rico.load_sheet(mem, data) {
			log.infof("sprites from %s", sheet)
		} else {
			log.errorf("%s: cant read this png", sheet)
		}
	}
}

load_r16 :: proc(mem: ^rico.Memory, path: string) -> (code: string, ok: bool) {
	data, read := file_read(path)
	if !read {
		log.errorf("can't read %s", path)
		return
	}

	code, ok = cart.read(mem, string(data), context.temp_allocator)

	if !ok {
		log.errorf("%s: not a rico16 cart", path)
	}

	return
}

load_png :: proc(mem: ^rico.Memory, path: string) -> (code: string, ok: bool) {
	data, read := file_read(path)
	if !read {
		log.errorf("can't read %s", path)
		return
	}

	c, perr := cart.read_png(mem, data, context.temp_allocator)
	if perr != .None {
		log.errorf("%s: %v", path, perr)
		return
	}

	return c, true
}

load_lua :: proc(mem: ^rico.Memory, path: string) -> (code: string, ok: bool) {
	data, read := file_read(path)
	if !read {
		log.errorf("can't read %s", path)
		return
	}

	mem.mode = .Standard
	mem.lang = .Fennel if strings.has_suffix(path, ".fnl") else .Lua
	load_art(mem, path)

	return string(data), true
}