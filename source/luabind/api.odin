package luabind

import "base:runtime"
import "core:c"
import "core:math"
import lua "vendor:lua/5.4"
import "rico16:rico"

@(private)
register_api :: proc(L: ^lua.State, mem: ^rico.Memory) {
	fns := [?]struct {
		name: cstring,
		fn: lua.CFunction,
	} {
		{"cls", l_cls},
		{"pset", l_pset},
		{"pget", l_pget},
		{"line", l_line},
		{"rect", l_rect},
		{"rectfill", l_rectfill},
		{"circ", l_circ},
		{"circfill", l_circfill},
		{"print", l_print},
		{"btn", l_btn},
		{"btnp", l_btnp},
		{"spr", l_spr},
		{"sprx", l_sprx},
		{"sset", l_sset},
		{"sget", l_sget},
		{"sprpal", l_sprpal},
		{"pal", l_pal},
		{"palt", l_palt},
		{"palset", l_palset},
		{"map", l_map},
		{"mset", l_mset},
		{"mget", l_mget},
		{"mapsize", l_mapsize},
		{"camera", l_camera},
		{"mode7", l_mode7},
		{"mode7line", l_mode7line},
		{"spoke", l_spoke},
		{"speek", l_speek},
		{"sslot", l_sslot},
		{"voice", l_voice},
		{"sfx", l_sfx},
		{"echo", l_echo},
		{"fget", l_fget},
		{"fset", l_fset},
		{"t", l_time},
		{"time", l_time},
		{"clip", l_clip},
		{"stat", l_stat},
		{"dset", l_dset},
		{"dget", l_dget},
		{"mosaic", l_mosaic},
		{"blend", l_blend},
		{"tint", l_tint},
		{"mlook", l_mlook},
	}

	for f in fns {
		lua.pushlightuserdata(L, mem)
		lua.pushcclosure(L, f.fn, 1)
		lua.setglobal(L, f.name)
	}
}

@(private)
get_mem :: proc "c" (L: ^lua.State) -> ^rico.Memory {
	return (^rico.Memory)(lua.touserdata(L, lua.REGISTRYINDEX - 1))
}

@(private)
arg_int :: proc "c" (L: ^lua.State, i: c.int) -> int {
	return int(math.floor(f64(check_number(L, i))))
}

@(private)
opt_int :: proc "c" (L: ^lua.State, i: c.int, def: int) -> int {
	return int(math.floor(f64(opt_number(L, i, Number(def)))))
}

@(private)
arg_col :: proc "c" (L: ^lua.State, i: c.int) -> u8 {
	return u8(opt_int(L, i, 7) & 15)
}

@(private)
l_cls :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.cls(get_mem(L), u8(opt_int(L, 1, 0) & 15))
	return 0
}

@(private)
l_pset :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.pset(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_col(L, 3))
	return 0
}

@(private)
l_pget :: proc "c" (L: ^lua.State) ->c.int {
	context = runtime.default_context()
	push_integer(L, Integer(rico.pget(get_mem(L), arg_int(L, 1), arg_int(L, 2))))
	return 1
}

@(private)
l_line :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.line(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_int(L, 4), arg_col(L, 5))
	return 0
}

@(private)
l_rect :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.rect(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_int(L,4), arg_col(L,5))
	return 0
}

@(private)
l_rectfill :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.rectfill(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_int(L, 4), arg_col(L,5))
	return 0
}

@(private)
l_circ :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.circ(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_col(L, 4))
	return 0
}

@(private)
l_circfill :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.circfill(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_col(L, 4))
	return 0
}

@(private)
l_print :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	x, y, col := opt_int(L, 2, 0), opt_int(L, 3, 0), arg_col(L, 4)
	s := string(lua.L_tostring(L, 1, nil))
	push_integer(L, Integer(rico.print(get_mem(L), s, x, y, col)))
	return 1
}

@(private)
arg_button :: proc "c" (L: ^lua.State) -> (b: rico.Button, player: int, ok: bool) {
	i := arg_int(L, 1)
	if i < 0 || i >= len(rico.Button) {
		return
	}

	return rico.Button(i), opt_int(L, 2, 0), true
}

@(private)
l_btn :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	b, p, ok := arg_button(L)
	lua.pushboolean(L, b32(ok && rico.btn(get_mem(L), b, p)))
	return 1
}

@(private)
l_btnp :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	b, p, ok := arg_button(L)
	lua.pushboolean(L, b32(ok && rico.btnp(get_mem(L), b, p)))

	return 1
}

@(private)
opt_num :: proc "c" (L: ^lua.State, i: c.int, def: f64) -> f64 {
	return f64(opt_number(L, i, Number(def)))
}

@(private)
l_spr :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	flip_x := bool(lua.toboolean(L, 4))
	flip_y := bool(lua.toboolean(L, 5))
	rico.spr(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), flip_x, flip_y,
		opt_int(L, 6, 1), opt_int(L, 7, 1))

	return 0
}

@(private)
l_sprx :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	cx := f64(check_number(L, 2))
	cy := f64(check_number(L, 3))
	sx := opt_num(L, 5, 1)

	rico.sprx(get_mem(L), arg_int(L, 1), cx, cy, opt_num(L, 4, 0), sx, opt_num(L, 6, sx),
		opt_int(L, 7, 1), opt_int(L, 8, 1))

	return 0
}

@(private)
l_sset :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	rico.sset(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_col(L,3))

	return 0
}

@(private)
l_sget :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	push_integer(L, Integer(rico.sget(get_mem(L), arg_int(L, 1), arg_int(L,2))))

	return 1
}

@(private)
l_sprpal :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	mem := get_mem(L)
	n := arg_int(L, 1)

	if n < 0 || n >= rico.MAX_SPRITES {
		push_integer(L, 0)
		return 1
	}

	if !lua.isnoneornil(L, 2) {
		rico.sprpal(mem, n, u8(arg_int(L, 2) & 15))
	}

	push_integer(L, Integer(mem.sprite_pal[n]))
	return 1
}

@(private)
l_pal :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)

	if lua.gettop(L) == 0 {
		rico.pal_reset(mem)
		return 0
	}

	rico.pal(mem, u8(arg_int(L, 1) & 15), u8(arg_int(L, 2) & 15))
	return 0
}

@(private)
l_palt :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)

	if lua.gettop(L) == 0 {
		rico.palt_reset(mem)
		return 0
	}

	rico.palt(mem, u8(arg_int(L, 1) & 15), bool(lua.toboolean(L, 2)))

	return 0
}

@(private)
l_palset :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	rico.palset(get_mem(L), u8(arg_int(L, 1) & 15), u8(arg_int(L, 2) & 15), u32(arg_int(L, 3) & 0xffffff))

	return 0
}

@(private)
l_map :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	only: u8 = 0
	if !lua.isnoneornil(L, 4) {
		only = 1 << uint(arg_int(L, 4) & 7)
	}

	rico.draw_map(get_mem(L), arg_int(L, 1), opt_int(L, 2, 0), opt_int(L, 3, 0), only)

	return 0
}

@(private)
l_mset :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	flip_x := bool(lua.toboolean(L, 5))
	flip_y := bool(lua.toboolean(L, 6))
	rico.mset(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_int(L, 4), flip_x, flip_y, opt_int(L, 7, -1))
	return 0
}

@(private)
l_mget :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	push_integer(L, Integer(rico.mget(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L,3))))

	return 1
}

@(private)
l_mapsize :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)
	layer := arg_int(L, 1)

	if layer < 0 || layer >= rico.MAP_LAYERS {
		push_integer(L, 0)
		push_integer(L, 0)

		return 2
	}

	if !lua.isnoneornil(L, 2) {
		rico.map_size(mem, layer, arg_int(L, 2), arg_int(L,3))
	}

	push_integer(L, Integer(mem.maps[layer].w))
	push_integer(L, Integer(mem.maps[layer].h))

	return 2
}

@(private)
l_camera :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	rico.camera(get_mem(L), opt_int(L, 1, 0), opt_int(L, 2, 0))

	return 0
}

@(private)
l_mode7 :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	x := f64(check_number(L, 2))
	y := f64(check_number(L, 3))

	rico.mode7(get_mem(L), arg_int(L, 1), x, y, opt_num(L, 4, 0), opt_num(L, 5, 32), opt_int(L, 6, 64))

	return 0
}

@(private)
l_mode7line :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	wx := f64(check_number(L, 3))
	wy := f64(check_number(L, 4))
	dx := f64(check_number(L, 5))
	dy := f64(check_number(L, 6))

	rico.mode7_line(get_mem(L), arg_int(L, 1), arg_int(L, 2), wx, wy, dx, dy)

	return 0
}

@(private)
l_spoke :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	rico.sound_poke(get_mem(L), arg_int(L, 1), arg_int(L, 2))

	return 0
}

@(private)
l_speek :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	push_integer(L, Integer(rico.sound_peek(get_mem(L), arg_int(L, 1))))

	return 1
}

@(private)
l_sslot :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	rico.set_slot(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), opt_int(L, 4, 57))

	return 0
}

@(private)
l_voice :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)

	if lua.gettop(L) <= 1 {
		rico.key_off(mem, opt_int(L, 1, -1))
		return 0
	}

	v := rico.key_on(mem, arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), opt_int(L, 4, 64), opt_int(L, 5, 0))
	push_integer(L, Integer(v))

	return 1
}

@(private)
l_sfx :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)
	n := arg_int(L, 1)

	if n < 0 {
		rico.sfx_stop(mem, opt_int(L, 2, -1))
		return 0
	}

	ch := rico.sfx_play(mem, n, opt_int(L, 2, -1), opt_int(L, 3, -1), opt_int(L, 4, 15))
	push_integer(L, Integer(ch))

	return 1
}

@(private)
l_echo :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)
	e := mem.echo

	rico.set_echo(mem, arg_int(L, 1), opt_int(L, 2, int(e.feedback)), opt_int(L, 3, int(e.vol)), opt_int(L, 4, int(e.fir)))
	push_integer(L, Integer(mem.echo.delay))

	return 1
}

@(private)
l_fget :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	f := rico.fget(get_mem(L), arg_int(L, 1))
	if lua.isnoneornil(L, 2) {
		push_integer(L, Integer(f))
		return 1
	}

	bit := uint(arg_int(L, 2) & 7)
	lua.pushboolean(L, b32(f >> bit & 1 != 0))
	return 1
}

@(private)
l_fset :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	mem := get_mem(L)
	n := arg_int(L, 1)

	if lua.gettop(L) < 3 {
		rico.fset(mem, n, u8(arg_int(L, 2) & 255))
		return 0
	}

	f := rico.fget(mem, n)
	bit := u8(1) << uint(arg_int(L, 2) & 7)
	if lua.toboolean(L, 3) {
		f |= bit
	} else {
		f &~= bit
	}

	rico.fset(mem, n, f)
	return 0
}

@(private)
l_time :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	push_integer(L, Integer(get_mem(L).frames))
	push_integer(L, 60)
	lua.arith(L, .DIV)

	return 1
}

@(private)
l_clip :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)

	if lua.gettop(L) == 0 {
		rico.clip_reset(mem)
		return 0
	}

	rico.clip(mem, arg_int(L, 1), arg_int(L, 2), arg_int(L, 3), arg_int(L, 4))
	return 0
}

@(private)
l_stat :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)

	switch arg_int(L, 1) {
	case 0:
		push_integer(L, Integer(mem.stats.cpu))
		push_integer(L, 100)
		lua.arith(L, .DIV)
	case 1:
		push_integer(L, Integer(mem.stats.fps))
	case 2:
		lua.getglobal(L, "collectgarbage")
		lua.pushstring(L, "count")
		lua.call(L, 1, 1)
	case:
		push_integer(L, 0)
	}

	return 1
}

@(private)
l_dset :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	rico.dset(get_mem(L), arg_int(L, 1), f32(check_number(L, 2)))
	return 0
}

@(private)
l_dget :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	v := rico.dget(get_mem(L), arg_int(L, 1))
	if math.floor(v) == v && abs(v) < 1e15 {
		push_integer(L, Integer(v))
		return 1
	}

	push_integer(L, Integer(f64(v) * 65536))
	push_integer(L, 65536)
	lua.arith(L, .DIV)
	return 1
}

@(private)
l_mosaic :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	rico.mosaic(get_mem(L), opt_int(L, 1, 1))
	return 0
}

@(private)
l_blend :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()
	mem := get_mem(L)

	if lua.isnoneornil(L, 1) {
		mem.blend = .Off
		return 0
	}

	switch string(lua.L_checkstring(L, 1)) {
	case "add":
		mem.blend = .Add
	case "sub":
		mem.blend = .Sub
	case "half":
		mem.blend = .Half
	case:
		lua.L_error(L, "blend takes \"add\", \"sub\", \"half\" or nothing")
	}
	return 0
}

@(private)
l_tint :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	if lua.isnoneornil(L, 1) {
		rico.tint(get_mem(L), 0, 0)
	} else {
		rico.tint(get_mem(L), u32(arg_int(L, 1) & 0xffffff), opt_int(L, 2, 8))
	}
	return 0
}

@(private)
l_mlook :: proc "c" (L: ^lua.State) -> c.int {
	context = runtime.default_context()

	t := rico.get_tile(get_mem(L), arg_int(L, 1), arg_int(L, 2), arg_int(L, 3))
	lua.pushboolean(L, b32(t & rico.TILE_FLIP_X != 0))
	lua.pushboolean(L, b32(t & rico.TILE_FLIP_Y != 0))
	if t & rico.TILE_OWN_PAL == 0 {
		return 2
	}

	push_integer(L, Integer(t >> rico.TILE_PAL_SHIFT))
	return 3
}