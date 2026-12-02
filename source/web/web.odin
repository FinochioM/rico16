package web

import "base:runtime"
import "core:c"
import "core:log"
import "core:mem"
import "core:strings"
import "rico16:backend_sdl3"
import "rico16:platform"
import "rico16:player"

foreign import env "env.o"

@(default_calling_convention = "c")
foreign env {
	puts :: proc(s: cstring) -> c.int ---
	emscripten_set_main_loop :: proc(loop: proc "c" (), fps: c.int, simulate_infinite_loop: b32) ---
	emscripten_cancel_main_loop :: proc() ---
}

heap: [32 * mem.Megabyte]byte
arena: mem.Arena

ctx: runtime.Context
game: player.Player

@(export)
web_start :: proc "c" (data: [^]byte, size: c.int) -> bool {
	context = runtime.default_context()
	#force_no_inline runtime._startup_runtime()

	mem.arena_init(&arena, heap[:])
	context.allocator = mem.arena_allocator(&arena)
	runtime.init_global_temporary_allocator(4 * mem.Megabyte, context.allocator)
	context.logger = log.Logger{log_line, nil, .Info, nil}
	ctx = context

	pf: platform.Interface = backend_sdl3.INTERFACE

	if !pf.init("RICO-16", 768, 672) {
		return false
	}

	if !player.start(&game, pf, data[:size], "cart") {
		return false
	}

	emscripten_set_main_loop(web_step, 0, false)
	return true
}

web_step :: proc "c" () {
	context = ctx

	if !player.step(&game) {
		emscripten_cancel_main_loop()
	}
}

log_line :: proc(data: rawptr, level: log.Level, text: string, options: log.Options, location := #caller_location) {
	puts(strings.clone_to_cstring(text, context.temp_allocator))
}