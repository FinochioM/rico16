#+build js
package main

import "base:runtime"
import "core:c"
import "core:log"
import "core:mem"
import "core:strings"

foreign import env "env.o"

@(default_calling_convention = "c")
foreign env {
	puts :: proc(s: cstring) -> c.int ---
	emscripten_set_main_loop :: proc(loop: proc "c" (), fps: c.int, simulate_infinite_loop: b32) ---
	emscripten_cancel_main_loop :: proc() ---
	aligned_alloc :: proc(align: c.size_t, size: c.size_t) -> rawptr ---
	realloc :: proc(ptr: rawptr, size: c.size_t) -> rawptr ---
	@(link_name = "free")
	c_free :: proc(ptr: rawptr) ---
}

CARTS :: "/carts"

ctx: runtime.Context
con: ^Console

@(export)
web_start :: proc "c" () -> bool {
	context = runtime.default_context()
	#force_no_inline runtime._startup_runtime()

	context.allocator = {heap_proc, nil}
	runtime.init_global_temporary_allocator(4 * mem.Megabyte, context.allocator)
	context.logger = log.Logger{log_line, nil, .Info, nil}
	ctx = context

	if dir_make(CARTS) {
		dir_set(CARTS)
	}

	con = new(Console)

	if !console_start(con, backend, "") {
		return false
	}

	emscripten_set_main_loop(web_step, 0, false)
	return true
}

web_step :: proc "c" () {
	context = ctx

	if !console_step(con) {
		emscripten_cancel_main_loop()
	}
}

heap_proc :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	align := max(alignment, 8)

	switch mode {
	case .Alloc, .Alloc_Non_Zeroed:
		p := aligned_alloc(c.size_t(align), c.size_t(mem.align_forward_int(size, align)))
		if p == nil {
			return nil, .Out_Of_Memory
		}
		if mode == .Alloc {
			mem.zero(p, size)
		}
		return ([^]byte)(p)[:size], nil

	case .Free:
		c_free(old)
		return nil, nil

	case .Resize, .Resize_Non_Zeroed:
		if old == nil {
			return heap_proc(data, .Alloc, size, alignment, nil, 0, loc)
		}

		p: rawptr
		if align <= 8 {
			p = realloc(old, c.size_t(size))
			if p == nil {
				return nil, .Out_Of_Memory
			}
		} else {
			p = aligned_alloc(c.size_t(align), c.size_t(mem.align_forward_int(size, align)))
			if p == nil {
				return nil, .Out_Of_Memory
			}
			mem.copy(p, old, min(size, old_size))
			c_free(old)
		}

		if mode == .Resize && size > old_size {
			mem.zero(rawptr(uintptr(p) + uintptr(old_size)), size - old_size)
		}
		return ([^]byte)(p)[:size], nil

	case .Free_All:
		return nil, .Mode_Not_Implemented

	case .Query_Features:
		set := (^mem.Allocator_Mode_Set)(old)
		if set != nil {
			set^ = {.Alloc, .Alloc_Non_Zeroed, .Free, .Resize, .Resize_Non_Zeroed, .Query_Features}
		}
		return nil, nil

	case .Query_Info:
		return nil, .Mode_Not_Implemented
	}

	return nil, nil
}

log_line :: proc(data: rawptr, level: log.Level, text: string, options: log.Options, location := #caller_location) {
	puts(strings.clone_to_cstring(text, context.temp_allocator))
}