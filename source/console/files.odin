package main

import "core:strings"

cart_name :: proc(path: string) -> string {
	_, file := path_split(path)

	for ext in ([]string{".r16.png", ".r16", ".lua"}) {
		if strings.has_suffix(file, ext) {
			return strings.trim_suffix(file, ext)
		}
	}

	return file
}

cat :: proc(a, b: string) -> string {
	return strings.concatenate({a, b}, context.temp_allocator)
}