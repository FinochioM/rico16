package libretro

import "base:runtime"
import "core:c"
import "core:slice"
import "core:time"
import "rico16:platform"
import "rico16:player"
import "rico16:rico"

ctx: runtime.Context
environment: Environment
video_refresh: Video_Refresh
audio_batch: Audio_Sample_Batch
input_poll: Input_Poll
input_state: Input_State

game: player.Player
rom: []byte
loaded: bool

@(export)
retro_api_version :: proc "c" () -> c.uint {
	return API_VERSION
}

@(export)
retro_set_environment :: proc "c" (cb: Environment) {
	environment = cb
}

@(export)
retro_set_video_refresh :: proc "c" (cb: Video_Refresh) {
	video_refresh = cb
}

@(export)
retro_set_audio_sample :: proc "c" (cb: Audio_Sample) {
}

@(export)
retro_set_audio_sample_batch :: proc "c" (cb: Audio_Sample_Batch) {
	audio_batch = cb
}

@(export)
retro_set_input_poll :: proc "c" (cb: Input_Poll) {
	input_poll = cb
}

@(export)
retro_set_input_state :: proc "c" (cb: Input_State) {
	input_state = cb
}

@(export)
retro_init :: proc "c" () {
	context = runtime.default_context()
	#force_no_inline runtime._startup_runtime()
	ctx = context
}

@(export)
retro_deinit :: proc "c" () {
}

@(export)
retro_get_system_info :: proc "c" (info: ^System_Info) {
	info^ = {
		library_name = "RICO-16",
		library_version = "0.7.0",
		valid_extensions = "png",
		need_fullpath = false,
		block_extract = false,
	}
}

@(export)
retro_get_system_av_info :: proc "c" (info: ^System_AV_Info) {
	context = ctx
	w, h := rico.screen_size(game.mem)

	info^ = {
		geometry = {
			base_width = c.uint(w),
			base_height = c.uint(h),
			max_width = rico.SCREEN_MAX_W,
			max_height = rico.SCREEN_MAX_H,
		},
		timing = {
			fps = 60,
			sample_rate = rico.SAMPLE_RATE,
		},
	}
}

@(export)
retro_set_controller_port_device :: proc "c" (port, device: c.uint) {
}

@(export)
retro_load_game :: proc "c" (info: ^Game_Info) -> bool {
	context = ctx

	if info == nil || info.data == nil {
		return false
	}

	format: c.int = PIXEL_FORMAT_XRGB8888
	if !environment(ENVIRONMENT_SET_PIXEL_FORMAT, &format) {
		return false
	}

	rom = slice.clone(([^]byte)(info.data)[:info.size])
	loaded = player.load(&game, rom, "cart", nil, nil)
	return loaded
}

@(export)
retro_load_game_special :: proc "c" (type: c.uint, info: ^Game_Info, num: c.size_t) -> bool {
	return false
}

@(export)
retro_unload_game :: proc "c" () {
	context = ctx

	if loaded {
		player.stop(&game)
	}

	game = {}
	loaded = false
	delete(rom)
	rom = nil
}

@(export)
retro_reset :: proc "c" () {
	context = ctx

	if !loaded {
		return
	}

	save := slice.clone(rico.save_bytes(game.mem))
	defer delete(save)

	player.stop(&game)
	game = {}
	loaded = player.load(&game, rom, "cart", save, nil)
}

@(export)
retro_run :: proc "c" () {
	context = ctx

	if !loaded {
		return
	}

	start := time.tick_now()
	input_poll()

	pads: [rico.MAX_PLAYERS]platform.Pad_State
	for port in 0..<rico.MAX_PLAYERS {
		for button, id in JOYPAD {
			if input_state(c.uint(port), DEVICE_JOYPAD, 0, c.uint(id)) != 0 {
				pads[port] += {button}
			}
		}
	}

	player.update(&game, pads)
	player.draw(&game)

	now := f64(time.tick_now()._nsec) / 1e9
	rico.count_frame(game.mem, time.duration_seconds(time.tick_since(start)), now)

	w, h := rico.screen_size(game.mem)
	rico.to_rgb(game.mem, game.pixels)
	video_refresh(raw_data(game.pixels), c.uint(w), c.uint(h), c.size_t(w * 4))

	free_all(context.temp_allocator)
}

@(export)
retro_get_region :: proc "c" () -> c.uint {
	return REGION_NTSC
}

@(export)
retro_serialize_size :: proc "c" () -> c.size_t {
	return 0
}

@(export)
retro_serialize :: proc "c" (data: rawptr, size: c.size_t) -> bool {
	return false
}

@(export)
retro_unserialize :: proc "c" (data: rawptr, size: c.size_t) -> bool {
	return false
}

@(export)
retro_cheat_reset :: proc "c" () {
}

@(export)
retro_cheat_set :: proc "c" (index: c.uint, enabled: bool, code: cstring) {
}

@(export)
retro_get_memory_data :: proc "c" (id: c.uint) -> rawptr {
	return nil
}

@(export)
retro_get_memory_size :: proc "c" (id: c.uint) -> c.size_t {
	return 0
}