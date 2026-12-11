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

is_cart :: proc(path: string) -> bool {
	lower := strings.to_lower(path, context.temp_allocator)
	return strings.has_suffix(lower, ".r16") || strings.has_suffix(lower, ".r16.png") || strings.has_suffix(lower, ".lua")
}