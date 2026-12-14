package luabind

import "core:c"
import "core:strings"
import lua "vendor:lua/5.4"

FENNEL_SRC :: #load("fennel.lua", string)

FENNEL_COMPILE : string : `local fennel, src = ...
local opts = {allowedGlobals = false, filename = "cart", correlate = true, ["error-pinpoint"] = false}
fennel.compileString(src, opts)
return fennel.compileString(src .. "\n(set _G._init _init) (set _G._update _update) (set _G._draw _draw)", opts)`

is_fennel :: proc(src: string) -> bool {
	for i in 0..<len(src) {
		switch src[i] {
		case ' ', '\t', '\r', '\n':
		case ';', '(':
			return true
		case:
			return false
		}
	}
	return false
}

compile_fennel :: proc(src: string, allocator := context.allocator) -> (out: string, err: string) {
	L := lua.L_newstate()
	defer lua.close(L)

	libs := [?]struct {
		name: cstring,
		open: lua.CFunction,
	} {
		{"_G", lua.open_base},
		{"table", lua.open_table},
		{"string", lua.open_string},
		{"math", lua.open_math},
		{"package", lua.open_package},
	}

	for lib in libs {
		lua.L_requiref(L, lib.name, lib.open, 1)
		lua.pop(L, 1)
	}

	if lua.L_loadbuffer(L, raw_data(FENNEL_COMPILE), c.size_t(len(FENNEL_COMPILE)), "=compile") != .OK {
		return "", fennel_error(L, allocator)
	}

	if lua.L_loadbuffer(L, raw_data(FENNEL_SRC), c.size_t(len(FENNEL_SRC)), "=fennel") != .OK {
		return "", fennel_error(L, allocator)
	}

	if lua.pcall(L, 0, 1, 0) != 0 {
		return "", fennel_error(L, allocator)
	}

	lua.pushlstring(L, cstring(raw_data(src)), c.size_t(len(src)))

	if lua.pcall(L, 2, 1, 0) != 0 {
		return "", fennel_error(L, allocator)
	}

	return strings.clone_from_cstring(lua.tostring(L, -1), allocator), ""
}

count_fennel_tokens :: proc(src: string) -> int {
	n := 0
	i := 0

	for i < len(src) {
		switch src[i] {
		case ' ', '\t', '\r', '\n', '(', ')', '[', ']', '{', '}', '\'', '`', ',':
			i += 1
		case ';':
			for i < len(src) && src[i] != '\n' {
				i += 1
			}
		case '"':
			i = skip_fennel_string(src, i)
			n += 1
		case:
			for i < len(src) && !is_fennel_break(src[i]) {
				i += 1
			}
			n += 1
		}
	}

	return n
}

@(private)
fennel_error :: proc(L: ^lua.State, allocator := context.allocator) -> string {
	msg := lua.tostring(L, -1)
	if msg == nil {
		return strings.clone("fennel: unknown error", allocator)
	}

	s := string(msg)
	if nl := strings.index_byte(s, '\n'); nl >= 0 {
		s = s[:nl]
	}
	return strings.clone(s, allocator)
}

@(private)
is_fennel_break :: proc(ch: u8) -> bool {
	switch ch {
	case ' ', '\t', '\r', '\n', '(', ')', '[', ']', '{', '}', '"', ';':
		return true
	}
	return false
}

@(private)
skip_fennel_string :: proc(src: string, i: int) -> int {
	j := i + 1

	for j < len(src) {
		switch src[j] {
		case '\\':
			j += 2
		case '"':
			return j + 1
		case:
			j += 1
		}
	}
	return len(src)
}