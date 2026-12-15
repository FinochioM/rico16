#+build !js
package main

import "core:os"
import "core:slice"
import "core:time"

Dir_Entry :: struct {
	name: string,
	is_dir: bool,
}

file_read :: proc(path: string, allocator := context.temp_allocator) -> ([]byte, bool) {
	data, err := os.read_entire_file(path, allocator)
	return data, err == nil
}

file_write :: proc(path: string, data: []byte, exe := false) -> bool {
	if exe {
		perm := os.Permissions_Read_All + os.Permissions_Execute_All + {.Write_User}
		return os.write_entire_file(path, data, perm) == nil
	}
	return os.write_entire_file(path, data) == nil
}

file_exists :: proc(path: string) -> bool {
	return os.is_file(path)
}

file_copy :: proc(dst, src: string) -> bool {
	return os.copy_file(dst, src) == nil
}

file_time :: proc(path: string) -> i64 {
	t, err := os.modification_time_by_path(path)
	if err != nil {
		return 0
	}
	return time.to_unix_nanoseconds(t)
}

file_abs :: proc(path: string, allocator := context.allocator) -> (string, bool) {
	abs, err := os.get_absolute_path(path, allocator)
	return abs, err == nil
}

dir_list :: proc(path: string) -> ([]Dir_Entry, bool) {
	infos, err := os.read_all_directory_by_path(path, context.temp_allocator)
	if err != nil {
		return nil, false
	}

	out := make([]Dir_Entry, len(infos), context.temp_allocator)
	for fi, i in infos {
		out[i] = {fi.name, fi.type == .Directory}
	}

	slice.sort_by(out, proc(a, b: Dir_Entry) -> bool {
		return a.name < b.name
	})

	return out, true
}

dir_make :: proc(path: string) -> bool {
	return os.make_directory_all(path) == nil
}

dir_set :: proc(path: string) -> bool {
	return os.set_working_directory(path) == nil
}

dir_get :: proc() -> string {
	wd, _ := os.get_working_directory(context.temp_allocator)
	return wd
}

path_split :: proc(path: string) -> (dir, file: string) {
	return os.split_path(path)
}

join :: proc(a, b: string) -> string {
	p, _ := os.join_path({a, b}, context.temp_allocator)
	return p
}

keep_dropped :: proc(path: string) -> string {
	return path
}

capture_dir :: proc() -> string {
	return dir_get()
}

deliver :: proc(path: string) {
}