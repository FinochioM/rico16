package libretro

import "core:c"
import "rico16:platform"

API_VERSION :: 1
DEVICE_JOYPAD :: 1
ENVIRONMENT_SET_PIXEL_FORMAT :: 10
PIXEL_FORMAT_XRGB8888 :: 1
REGION_NTSC :: 0
MEMORY_SAVE_RAM :: 0

System_Info :: struct {
    library_name: cstring,
    library_version: cstring,
    valid_extensions: cstring,
    need_fullpath: bool,
    block_extract: bool,
}

Game_Geometry :: struct {
    base_width: c.uint,
    base_height: c.uint,
    max_width: c.uint,
    max_height: c.uint,
    aspect_ratio: f32,
}

System_Timing :: struct {
    fps: f64,
    sample_rate: f64,
}

System_AV_Info :: struct {
    geometry: Game_Geometry,
    timing: System_Timing
}

Game_Info :: struct {
    path: cstring,
    data: rawptr,
    size: c.size_t,
    meta: cstring,
}

Environment :: #type proc "c" (cmd: c.uint, data: rawptr) -> bool
Video_Refresh :: #type proc "c" (data: rawptr, width, height: c.uint, pitch: c.size_t)
Audio_Sample :: #type proc "c" (left, right: i16)
Audio_Sample_Batch :: #type proc "c" (data: [^]i16, frames: c.size_t) -> c.size_t
Input_Poll :: #type proc "c" ()
Input_State :: #type proc "c" (port, device, index, id: c.uint) -> i16

JOYPAD :: [12]platform.Pad_Button {
    .B, .Y, .Select, .Start,
    .Up, .Down, .Left, .Right,
    .A, .X, .L, .R,
}