package luabind

import "core:c"
import "core:fmt"
import "core:strings"
import lua "vendor:lua/5.4"
import "rico16:rico"
import "rico16:script"
import "base:runtime"
import "core:math"
import "core:strconv"

MAX_TOKENS :: 16384
HOOK_COUNT :: 100000
LISTS_SRC :: #load("lists.lua", string)
TIMERS_SRC :: #load("timers.lua", string)

Stop_Check :: proc() -> bool

Cart :: struct {
	L: ^lua.State,
	mem: ^rico.Memory,
	err: string,
	tokens: int,
	warning: string,
	source: string,
}

load :: proc(cart: ^Cart, mem: ^rico.Memory, source: []byte, name:string, stop: Stop_Check = nil)-> bool {
	unload(cart)

	cart.mem = mem
	cart.source = strings.clone(string(source))

	cart.tokens = count_tokens(string(source), mem.lang)
	if cart.tokens > MAX_TOKENS {
		cart.err = fmt.aprintf("%s: too many tokens (%d / %d)", name, cart.tokens, MAX_TOKENS)

		return false
	}

	code := source
	if mem.lang == .Fennel {
		lua_src, err := compile_fennel(string(source), context.temp_allocator)
		if err != "" {
			cart.err = strings.clone(err)
			add_place(cart)
			return false
		}
		code = transmute([]byte)lua_src
	} else {
		lua_src, err, line := script.compile(string(source), context.temp_allocator)
		if err != "" {
			cart.err = fmt.aprintf("%s:%d: %s", name, line, err)
			add_place(cart)
			return false
		}
		code = transmute([]byte)lua_src
	}

	cart.L = lua.L_newstate()
	open_libs(cart.L)
	register_api(cart.L, mem)

	if lua.L_loadbuffer(cart.L, raw_data(LISTS_SRC), c.size_t(len(LISTS_SRC)), "=lists") == .OK {
		lua.pcall(cart.L, 0, 0, 0)
	}


	if lua.L_loadbuffer(cart.L, raw_data(TIMERS_SRC), c.size_t(len(TIMERS_SRC)), "=timers") == .OK {
		lua.pcall(cart.L, 0, 1, 0)
		lua.setfield(cart.L, lua.REGISTRYINDEX, "rico_timers")
	}

	if stop != nil {
		lua.pushlightuserdata(cart.L, rawptr(stop))
		lua.setfield(cart.L, lua.REGISTRYINDEX, "rico_stop")
		lua.sethook(cart.L, stop_hook, lua.MASKCOUNT, HOOK_COUNT)
	}

	cname := strings.clone_to_cstring(strings.concatenate({"@", name},
		context.temp_allocator), context.temp_allocator)

	if lua.L_loadbuffer(cart.L, raw_data(code), c.size_t(len(code)), cname) != .OK {
		set_error(cart)
		return false
	}

	if lua.pcall(cart.L, 0, 0, 0) != 0 {
		set_error(cart)
		return false
	}

	call(cart, "_init")
	return cart.err == ""
}

unload :: proc(cart: ^Cart) {
	if cart.L != nil {
		lua.close(cart.L)
	}

	delete(cart.err)
	delete(cart.warning)
	delete(cart.source)
	cart^ = {}
}

update :: proc(cart: ^Cart) {
	if cart.mem != nil {
		cart.mem.frames += 1
	}

	run_timers(cart)
	call(cart, "_update")
}

@(private)
run_timers :: proc(cart: ^Cart) {
	if cart.L == nil || cart.err != "" {
		return
	}

	lua.getfield(cart.L, lua.REGISTRYINDEX, "rico_timers")
	if lua.pcall(cart.L, 0, 0, 0) != 0 {
		set_error(cart)
	}
}

draw :: proc(cart: ^Cart) {
	call(cart, "_draw")
	run_scan(cart)
}

@(private)
run_scan :: proc(cart: ^Cart) {
	if cart.mem == nil {
		return
	}

	mem := cart.mem
	mem.scan.on = false

	if cart.L == nil || cart.err != "" {
		return
	}

	if lua.getglobal(cart.L, "_scan") != c.int(lua.Type.FUNCTION) {
		lua.pop(cart.L, 1)
		return
	}

	_, h := rico.screen_size(mem)
	palettes, tint := mem.palettes, mem.tint

	for y in 0..<h {
		lua.pushvalue(cart.L, -1)
		push_integer(cart.L, Integer(y))
		if lua.pcall(cart.L, 1, 2, 0) != 0 {
			set_error(cart)
			break
		}

		mem.scan.shift[y] = result_int(cart.L, -2, 0)
		mem.scan.line[y] = result_int(cart.L, -1, y)
		mem.scan.palettes[y] = mem.palettes
		mem.scan.tints[y] = mem.tint
		lua.pop(cart.L, 2)
	}

	lua.pop(cart.L, 1)
	mem.palettes, mem.tint = palettes, tint
	mem.scan.on = cart.err == ""
}

@(private)
result_int :: proc(L: ^lua.State, i: c.int, def: int) -> int {
	if lua.type(L, i) != .NUMBER {
		return def
	}

	v := opt_num(L, i, 0)
	if v > -10000 && v < 10000 {
		return int(math.floor(v))
	}
	return def
}

call :: proc(cart: ^Cart, fn: cstring) {
	if cart.L == nil || cart.err != "" {
		return
	}

	if lua.getglobal(cart.L, fn) != c.int(lua.Type.FUNCTION) {
		lua.pop(cart.L, 1)
		return
	}

	if lua.pcall(cart.L, 0, 0, 0) != 0 {
		set_error(cart)
	}
}

@(private)
set_error :: proc(cart: ^Cart) {
	msg := lua.tostring(cart.L, -1)
	cart.err = strings.clone_from_cstring(msg if msg != nil else "unknown error")
	lua.pop(cart.L, 1)
	add_place(cart)
	add_hint(cart)
}

check_names :: proc(cart: ^Cart, source: string) {
	if cart.L == nil || cart.mem.lang == .Fennel {
		return
	}

	known := make([dynamic]string, context.temp_allocator)
	lua.pushglobaltable(cart.L)
	lua.pushnil(cart.L)
	for lua.next(cart.L, -2) != 0 {
		lua.pop(cart.L, 1)
		if lua.type(cart.L, -1) == .STRING {
			append(&known, strings.clone_from_cstring(lua.tostring(cart.L, -1), context.temp_allocator))
		}
	}
	lua.pop(cart.L, 1)

	cart.warning = strings.join(script.check_names(source, known[:]), "\n")
	add_hint(cart)
}

@(private)
add_hint :: proc(cart: ^Cart) {
	rest := cart.warning
	for line in strings.split_lines_iterator(&rest) {
		name := strings.split(line, "'", context.temp_allocator)[1]
		if strings.contains(cart.err, fmt.tprintf("global '%s'", name)) {
			err := fmt.aprintf("%s\n%s", cart.err, line)
		delete(cart.err)
			cart.err = err
			return
		}
	}
}

@(private)
open_libs :: proc(L: ^lua.State) {
	libs := [?]struct {
		name: cstring,
		open: lua.CFunction,
	} {
		{"_G", lua.open_base},
		{"table", lua.open_table},
		{"string", lua.open_string},
		{"math", lua.open_math},
		{"coroutine", lua.open_coroutine},
		{"utf8", lua.open_utf8},
	}

	for lib in libs {
		lua.L_requiref(L, lib.name, lib.open, 1)
		lua.pop(L, 1)
	}

	lua.pushnil(L)
	lua.setglobal(L, "dofile")
	lua.pushnil(L)
	lua.setglobal(L, "loadfile")
}

@(private)
stop_hook :: proc "c" (L: ^lua.State, ar: ^lua.Debug) {
	context = runtime.default_context()

	lua.getfield(L, lua.REGISTRYINDEX, "rico_stop")
	stop := Stop_Check(lua.touserdata(L, -1))
	lua.pop(L, 1)

	if stop != nil && stop() {
		lua.L_error(L, "stopped with esc")
	}
}

@(private)
add_place :: proc(cart: ^Cart) {
	for part in strings.split(cart.err, ":", context.temp_allocator) {
		line, ok := strconv.parse_int(part, 10)
		if !ok {
			continue
		}

		place := script.line_name(cart.source, line)
		if strings.has_prefix(place, "tab") {
			err := fmt.aprintf("%s\n%s", cart.err, place)
			delete(cart.err)
			cart.err = err
		}
		return
	}
}