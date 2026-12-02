package luabind

import lua "vendor:lua/5.4"

when ODIN_ARCH == .wasm32 || ODIN_ARCH == .wasm64p32 {
	Number :: distinct f64
	Integer :: distinct i64

	foreign import lualib "env.o"

	@(default_calling_convention = "c")
	foreign lualib {
		@(link_name = "rico_checknumber")
		check_number :: proc(L: ^lua.State, arg: i32) -> Number ---
		@(link_name = "rico_optnumber")
		opt_number :: proc(L: ^lua.State, arg: i32, def: Number) -> Number ---
		@(link_name = "rico_pushinteger")
		push_integer :: proc(L: ^lua.State, n: Integer) ---
	}
} else {
	Number :: lua.Number
	Integer :: lua.Integer

	check_number :: lua.L_checknumber
	opt_number :: lua.L_optnumber
	push_integer :: lua.pushinteger
}