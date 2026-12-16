package main

import "core:strings"
import "core:log"
import "rico16:rico"

cart_name :: proc(path: string) -> string {
	_, file := path_split(path)

	for ext in ([]string{".r16.png", ".r16", ".lua", ".fnl"}) {
		if strings.has_suffix(file, ext) {
			return strings.trim_suffix(file, ext)
		}
	}

	return file
}

cat :: proc(a, b: string) -> string {
	return strings.concatenate({a, b}, context.temp_allocator)
}

is_cart :: proc(path: string) -> bool {
	lower := strings.to_lower(path, context.temp_allocator)
	return strings.has_suffix(lower, ".r16") || strings.has_suffix(lower, ".r16.png") || strings.has_suffix(lower, ".lua") || strings.has_suffix(lower, ".fnl")
}

save_path :: proc(path: string) -> string {
	dir, _ := path_split(path)
	return join(dir, cat(cart_name(path), ".sav"))
}

write_save :: proc(mem: ^rico.Memory, path: string) {
	if !mem.save.dirty {
		return
	}

	mem.save.dirty = false
	if !file_write(path, rico.save_bytes(mem)) {
		log.warnf("can't write %s", path)
	}
}