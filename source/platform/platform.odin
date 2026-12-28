package platform

// extra key that won't be part of the pad in the future
Key :: enum u8 {
	Tab, Escape, Enter, Backspace, Up, Down,
	Left, Right, Home, End, Page_Up, Page_Down, Delete,
	F1, F2, F3, F4, F5, F6, F7, F8,
}

Keys :: bit_set[Key]

Mod :: enum u8 {
	Ctrl, Shift,
}

Mods :: bit_set[Mod; u8]

Mouse_Button :: enum u8 {
	Left, Right, Middle,
}

Mouse_Buttons :: bit_set[Mouse_Button; u8]

Mouse :: struct {
	x, y: int,
	buttons: Mouse_Buttons,
	wheel: int,
}

Pad_Button :: enum u8 {
	Left, Right, Up, Down,
	A, B, X, Y,
	L, R, Start, Select,
}

Pad_State :: bit_set[Pad_Button; u16]

MAX_PADS :: 4

// this represents everything the console needs from the machine it runs on.
// backends would fill this in and the console picks one at compile time.
Interface :: struct #all_or_none {
	init: proc(title: string, width, height: int) -> bool,
	shutdown: proc(),
	process_events: proc() -> bool,
	present: proc(pixels: []u32, width, height: int),
	time: proc() -> f64,
	key_pressed: proc(k: Key) -> bool,
	pad: proc(player:int) -> Pad_State,
	audio_open: proc(sample_rate:int) -> bool,
	audio_queued: proc()-> int,
	audio_push: proc(samples: []f32),
	text_input: proc() -> string,
	mods: proc() -> Mods,
	shortcut: proc() -> u8,
	mouse: proc() -> Mouse,
	get_clipboard: proc() -> string,
	set_clipboard: proc(text: string),
	show_cursor: proc(show: bool),
	set_icon: proc(pixels: []u32, width, height: int),
	escape_down: proc() -> bool,
	dropped: proc() -> string,
}
