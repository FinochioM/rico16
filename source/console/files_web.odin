#+build js
package main

import "core:c"
import "core:path/slashpath"
import "core:slice"
import "core:strings"

foreign import env "env.o"

Dir_Entry :: struct {
	name: string,
	is_dir: bool,
}

DIR :: struct {}

dirent :: struct {
	d_ino: u64,
	d_off: i64,
	d_reclen: u16,
	d_type: u8,
	d_name: [256]u8,
}

FILE :: struct {}

DT_DIR :: 4
SEEK_SET :: 0
SEEK_END :: 2

@(default_calling_convention = "c")
foreign env {
	opendir :: proc(path: cstring) -> ^DIR ---
	readdir :: proc(d: ^DIR) -> ^dirent ---
	closedir :: proc(d: ^DIR) -> c.int ---
	mkdir :: proc(path: cstring, mode: u32) -> c.int ---
	chdir :: proc(path: cstring) -> c.int ---
	getcwd :: proc(buf: [^]u8, size: c.size_t) -> cstring ---
	fopen :: proc(path: cstring, mode: cstring) -> ^FILE ---
	fclose :: proc(f: ^FILE) -> c.int ---
	fread :: proc(buf: rawptr, size: c.size_t, n: c.size_t, f: ^FILE) -> c.size_t ---
	fwrite :: proc(buf: rawptr, size: c.size_t, n: c.size_t, f: ^FILE) -> c.size_t ---
	fseek :: proc(f: ^FILE, offset: c.long, whence: c.int) -> c.int ---
	ftell :: proc(f: ^FILE) -> c.long ---
}

cstr :: proc(s: string) -> cstring {
	return strings.clone_to_cstring(s, context.temp_allocator)
}

is_dir :: proc(path: string) -> bool {
	d := opendir(cstr(path))
	if d == nil {
		return false
	}
	closedir(d)
	return true
}

file_read :: proc(path: string, allocator := context.temp_allocator) -> ([]byte, bool) {
	if is_dir(path) {
		return nil, false
	}

	f := fopen(cstr(path), "rb")
	if f == nil {
		return nil, false
	}
	defer fclose(f)

	fseek(f, 0, SEEK_END)
	size := int(ftell(f))
	fseek(f, 0, SEEK_SET)

	if size < 0 {
		return nil, false
	}

	data := make([]byte, size, allocator)
	if size > 0 && int(fread(raw_data(data), 1, c.size_t(size), f)) != size {
		return nil, false
	}

	return data, true
}

file_write :: proc(path: string, data: []byte, exe := false) -> bool {
	f := fopen(cstr(path), "wb")
	if f == nil {
		return false
	}
	defer fclose(f)

	if len(data) == 0 {
		return true
	}

	return int(fwrite(raw_data(data), 1, c.size_t(len(data)), f)) == len(data)
}

file_exists :: proc(path: string) -> bool {
	if is_dir(path) {
		return false
	}

	f := fopen(cstr(path), "rb")
	if f == nil {
		return false
	}
	fclose(f)
	return true
}

file_copy :: proc(dst, src: string) -> bool {
	data, ok := file_read(src)
	return ok && file_write(dst, data)
}

file_time :: proc(path: string) -> i64 {
	return 0
}

file_abs :: proc(path: string, allocator := context.allocator) -> (string, bool) {
	if strings.has_prefix(path, "/") {
		return slashpath.clean(path, allocator), true
	}
	return slashpath.join({dir_get(), path}, allocator), true
}

dir_list :: proc(path: string) -> ([]Dir_Entry, bool) {
	d := opendir(cstr(path))
	if d == nil {
		return nil, false
	}
	defer closedir(d)

	out := make([dynamic]Dir_Entry, context.temp_allocator)
	for e := readdir(d); e != nil; e = readdir(d) {
		name := strings.clone(string(cstring(&e.d_name[0])), context.temp_allocator)
		if name == "." || name == ".." {
			continue
		}
		append(&out, Dir_Entry{name, e.d_type == DT_DIR})
	}

	slice.sort_by(out[:], proc(a, b: Dir_Entry) -> bool {
		return a.name < b.name
	})

	return out[:], true
}

dir_make :: proc(path: string) -> bool {
	parts := strings.split(path, "/", context.temp_allocator)
	cur := "/" if strings.has_prefix(path, "/") else ""

	for p in parts {
		if p == "" {
			continue
		}
		cur = slashpath.join({cur, p}, context.temp_allocator)
		if !is_dir(cur) && mkdir(cstr(cur), 0o777) != 0 {
			return false
		}
	}

	return true
}

dir_set :: proc(path: string) -> bool {
	return chdir(cstr(path)) == 0
}

dir_get :: proc() -> string {
	buf := make([]u8, 1024, context.temp_allocator)
	if getcwd(raw_data(buf), 1024) == nil {
		return "/"
	}
	return string(cstring(raw_data(buf)))
}

path_split :: proc(path: string) -> (dir, file: string) {
	dir, file = slashpath.split(path)
	if len(dir) > 1 {
		dir = dir[:len(dir) - 1]
	}
	return
}

join :: proc(a, b: string) -> string {
	return slashpath.join({a, b}, context.temp_allocator)
}

keep_dropped :: proc(path: string) -> string {
	_, file := path_split(path)
	if !file_copy(file, path) {
		return path
	}
	return file
}

capture_dir :: proc() -> string {
	return "/tmp"
}

deliver :: proc(path: string) {
	download(path)
}