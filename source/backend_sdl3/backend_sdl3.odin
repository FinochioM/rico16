package backend_sdl3

import "core:log"
import "core:strings"
import sdl "vendor:sdl3"
import "rico16:platform"

INTERFACE :: platform.Interface {
	init = init,
	shutdown = shutdown,
	process_events = process_events,
	present = present,
	time = time,
	key_pressed = key_pressed,
	pad = pad,
	audio_open = audio_open,
	audio_queued = audio_queued,
	audio_push = audio_push,
	text_input = text_input,
	mods = mods,
	shortcut = shortcut,
	mouse = mouse,
	get_clipboard = get_clipboard,
	set_clipboard = set_clipboard,
	show_cursor = show_cursor,
	set_icon = set_icon,
	escape_down = escape_down,
	dropped = dropped,
}

window: ^sdl.Window
renderer: ^sdl.Renderer
texture: ^sdl.Texture
tex_w, tex_h: int
gamepads: [platform.MAX_PADS] ^sdl.Gamepad
audio: ^sdl.AudioStream
pressed: platform.Keys
typed: [64]u8
typed_len: int
wheel: int
shortcut_key: u8
cursor_shown := true
drop_path: [1024]u8
drop_len: int

REPEATS :: platform.Keys{.Backspace, .Delete, .Left, .Right, .Up, .Down, .Page_Up, .Page_Down}

STICK_DEADZONE :: 12000

init :: proc(title: string, width, height: int) -> bool {
	if !sdl.Init({.VIDEO, .GAMEPAD, .AUDIO}) {
		log.errorf("SDL_Init failed: %s", sdl.GetError())
		return false
	}

	ctitle := strings.clone_to_cstring(title, context.temp_allocator)
	window = sdl.CreateWindow(ctitle, i32(width), i32(height), {.RESIZABLE})
	if window == nil {
		log.errorf("SDL_CreateWindow failed: %s", sdl.GetError())
		return false
	}

	renderer = sdl.CreateRenderer(window, nil)
	if renderer == nil {
		log.errorf("SDL_CreateRenderer failed %s", sdl.GetError())
		return false
	}

	sdl.SetRenderVSync(renderer, 1)

	_ = sdl.StartTextInput(window)

	return true
}

shutdown :: proc() {
	for gp in gamepads {
		if gp != nil {
			sdl.CloseGamepad(gp)
		}
	}

	if audio != nil {
		sdl.DestroyAudioStream(audio)
	}

	if texture != nil {
		sdl.DestroyTexture(texture)
	}
	sdl.DestroyRenderer(renderer)

	sdl.DestroyWindow(window)
	sdl.Quit()
}

process_events :: proc() -> bool {
	e: sdl.Event

	pressed = {}
	typed_len = 0
	wheel = 0
	shortcut_key = 0
	drop_len = 0

	for sdl.PollEvent(&e) {
		#partial switch e.type {
			case .QUIT:
				return false
			case .KEY_DOWN:
				if k, ok:= key_of(e.key.scancode); ok && (!e.key.repeat || k in REPEATS) {
					pressed += {k}
				}
				if e.key.mod & CTRL_MODS != {} {
					shortcut_key = shortcut_of(e.key.scancode)
				}
				if e.key.mod & CTRL_MODS != {} && !e.key.repeat {
					#partial switch e.key.scancode {
					case ._6:
						pressed += {.F6}
					case ._7:
						pressed += {.F7}
					case ._8:
						pressed += {.F8}
					}
				}
			case .TEXT_INPUT:
				if sdl.GetModState() & CTRL_MODS == {} {
					typed_len += copy(typed[typed_len:], string(e.text.text))
				}
			case .MOUSE_WHEEL:
				wheel += int(e.wheel.integer_y)
			case .GAMEPAD_ADDED:
				open_gamepad(e.gdevice.which)
			case .GAMEPAD_REMOVED:
				close_gamepad(e.gdevice.which)
			case .DROP_FILE:
				if e.drop.data != nil {
					drop_len = copy(drop_path[:], string(e.drop.data))
				}
		}
	}

	return true
}

present :: proc(pixels: []u32, width, height: int) {
	if texture == nil || tex_w != width || tex_h != height {
		if texture != nil {
			sdl.DestroyTexture(texture)
		}

		texture = sdl.CreateTexture(renderer, .XRGB8888, .STREAMING, i32(width), i32(height))
		sdl.SetTextureScaleMode(texture, .NEAREST)
		sdl.SetRenderLogicalPresentation(renderer, i32(width), i32(height), .INTEGER_SCALE)

		tex_w, tex_h = width, height
	}

	sdl.UpdateTexture(texture, nil, raw_data(pixels), i32(width * 4))

	sdl.SetRenderDrawColor(renderer, 0, 0, 0, 255)
	sdl.RenderClear(renderer)
	sdl.RenderTexture(renderer, texture, nil, nil)
	sdl.RenderPresent(renderer)
}

time :: proc() -> f64 {
	return f64(sdl.GetTicksNS()) / 1e9
}

key_pressed :: proc(k: platform.Key) -> bool {
	return k in pressed
}

open_gamepad :: proc(id: sdl.JoystickID) {
	for &slot in gamepads {
		if slot == nil {
			slot = sdl.OpenGamepad(id)
			log.infof("gamepad connected: %s", sdl.GetGamepadName(slot))
			return
		}
	}
}

close_gamepad :: proc(id: sdl.JoystickID) {
	for &slot in gamepads {
		if slot != nil && sdl.GetGamepadID(slot) == id {
			sdl.CloseGamepad(slot)
			slot = nil
		}
	}
}

pad :: proc(player: int) -> platform.Pad_State {
	s: platform.Pad_State

	if player < 0 || player >= platform.MAX_PADS {
		return s
	}

	if player == 0 {
		keys := sdl.GetKeyboardState(nil)
		if keys[sdl.Scancode.LEFT] {s+= {.Left}}
		if keys[sdl.Scancode.RIGHT] {s+= {.Right}}
		if keys[sdl.Scancode.UP] {s+= {.Up}}
		if keys[sdl.Scancode.DOWN] {s+= {.Down}}
		if keys[sdl.Scancode.X] {s+= {.A}}
		if keys[sdl.Scancode.Z] {s+= {.B}}
		if keys[sdl.Scancode.S] {s+= {.X}}
		if keys[sdl.Scancode.A] {s+= {.Y}}
		if keys[sdl.Scancode.Q] {s+= {.L}}
		if keys[sdl.Scancode.W] {s+= {.R}}
		if keys[sdl.Scancode.RETURN] {s+= {.Start}}
		if keys[sdl.Scancode.RSHIFT] {s+= {.Select}}
	}

	gp := gamepads[player]
	if gp == nil {
		return s
	}

	//we follow snes layout for now
	if sdl.GetGamepadButton(gp, .DPAD_LEFT) {s += {.Left}}
	if sdl.GetGamepadButton(gp, .DPAD_RIGHT) {s += {.Right}}
	if sdl.GetGamepadButton(gp, .DPAD_UP) {s += {.Up}}
	if sdl.GetGamepadButton(gp, .DPAD_DOWN) {s += {.Down}}
	if sdl.GetGamepadButton(gp, .EAST) {s += {.A}}
	if sdl.GetGamepadButton(gp, .SOUTH) {s += {.B}}
	if sdl.GetGamepadButton(gp, .NORTH) {s += {.X}}
	if sdl.GetGamepadButton(gp, .WEST) {s += {.Y}}
	if sdl.GetGamepadButton(gp, .LEFT_SHOULDER) {s += {.L}}
	if sdl.GetGamepadButton(gp, .RIGHT_SHOULDER) {s += {.R}}
	if sdl.GetGamepadButton(gp, .START) {s += {.Start}}
	if sdl.GetGamepadButton(gp, .BACK) {s += {.Select}}

	lx := sdl.GetGamepadAxis(gp, .LEFTX)
	ly := sdl.GetGamepadAxis(gp, .LEFTY)

	if lx < -STICK_DEADZONE { s+={.Left}}
	if lx > STICK_DEADZONE {s +={.Right}}
	if ly < -STICK_DEADZONE {s+={.Up}}
	if ly > STICK_DEADZONE {s+={.Down}}

	return s
}

audio_open :: proc(sample_rate: int) -> bool {
	spec := sdl.AudioSpec {
		format = .F32,
		channels = 2,
		freq = i32(sample_rate),
	}

	audio = sdl.OpenAudioDeviceStream(sdl.AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, nil, nil)

	if audio == nil {
		log.errorf("SDL_OpenAudioDeviceStream failed: %s", sdl.GetError())
		return false
	}

	sdl.ResumeAudioStreamDevice(audio)
	return true
}

audio_queued :: proc() -> int {
	if audio == nil {
		return 0
	}

	return int(sdl.GetAudioStreamQueued(audio)) / (2 * size_of(f32))
}

audio_push :: proc(samples: []f32) {
	if audio == nil || len(samples) == 0 {
		return
	}

	sdl.PutAudioStreamData(audio, raw_data(samples), i32(len(samples) * size_of(f32)))
}

text_input :: proc() -> string {
	return string(typed[:typed_len])
}

key_of :: proc(sc: sdl.Scancode) -> (platform.Key, bool) {
	#partial switch sc {
		case .TAB:
			return .Tab, true
		case .ESCAPE:
			return .Escape, true
		case .RETURN, .KP_ENTER:
			return .Enter, true
		case .BACKSPACE:
			return .Backspace, true
		case .UP:
			return .Up, true
		case .DOWN:
			return .Down, true
		case .LEFT:
			return .Left, true
		case .RIGHT:
			return .Right, true
		case .HOME:
			return .Home, true
		case .END:
			return .End, true
		case .PAGEUP:
			return .Page_Up, true
		case .PAGEDOWN:
			return .Page_Down, true
		case .DELETE:
			return .Delete, true
		case .F1:
			return .F1, true
		case .F2:
			return .F2, true
		case .F3:
			return .F3, true
		case .F4:
			return .F4, true
		case .F5:
			return .F5, true
		case .F6:
			return .F6, true
		case .F8:
			return .F8, true
		case .F7:
		return .F7, true
	}

	return {}, false
}

when ODIN_OS == .Darwin {
	CTRL_MODS :: sdl.KMOD_CTRL + sdl.KMOD_GUI
} else {
	CTRL_MODS :: sdl.KMOD_CTRL
}

mods :: proc() -> platform.Mods {
	m := sdl.GetModState()
	out: platform.Mods

	if m & CTRL_MODS != {} {out += {.Ctrl}}
	if m & sdl.KMOD_SHIFT != {} {out += {.Shift}}

	return out
}

shortcut :: proc() -> u8 {
	return shortcut_key
}

mouse :: proc() -> platform.Mouse {
	wx, wy: f32
	b := sdl.GetMouseState(&wx, &wy)

	x, y: f32
	sdl.RenderCoordinatesFromWindow(renderer, wx, wy, &x, &y)

	m := platform.Mouse {
		x = int(x),
		y = int(y),
		wheel = wheel,
	}

	if .LEFT in b {m.buttons += {.Left}}
	if .RIGHT in b {m.buttons += {.Right}}
	if .MIDDLE in b {m.buttons += {.Middle}}

	return m
}

shortcut_of :: proc(sc: sdl.Scancode) -> u8 {
	#partial switch sc {
		case .A..=.Z:
			return 'a' + u8(int(sc) - int(sdl.Scancode.A))
		case ._1..=._9:
			return '1' + u8(int(sc) - int(sdl.Scancode._1))
		case ._0:
			return '0'
		case .TAB:
			return '\t'
	}

	return 0
}

get_clipboard :: proc() -> string {
	text := sdl.GetClipboardText()
	if text == nil {
		return ""
	}
	defer sdl.free(text)

	return strings.clone(string(cstring(text)), context.temp_allocator)
}

set_clipboard :: proc(text: string) {
	sdl.SetClipboardText(strings.clone_to_cstring(text, context.temp_allocator))
}

show_cursor :: proc(show: bool) {
	if show == cursor_shown {
		return
	}

	cursor_shown = show
	if show {
		_ = sdl.ShowCursor()
	} else {
		_ = sdl.HideCursor()
	}
}

set_icon :: proc(pixels: []u32, width, height: int) {
	if window == nil || len(pixels) < width * height {
		return
	}

	s := sdl.CreateSurfaceFrom(i32(width), i32(height), .ARGB8888, raw_data(pixels), i32(width * 4))
	if s == nil {
		return
	}
	defer sdl.DestroySurface(s)

	_ = sdl.SetWindowIcon(window, s)
}

escape_down :: proc() -> bool {
	sdl.PumpEvents()
	return sdl.GetKeyboardState(nil)[sdl.Scancode.ESCAPE]
}

dropped :: proc() -> string {
	return string(drop_path[:drop_len])
}