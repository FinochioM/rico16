package main

import "core:strings"
import "rico16:cart"
import "rico16:editors"
import "rico16:luabind"
import "rico16:rico"

HELLO_CODE :: `function _init()
  x = 120
  y = 100
end

function _update()
  if btn(0) then x = x - 1 end
  if btn(1) then x = x + 1 end
end

function _draw()
  cls(4)
  print("hello rico", 106, 80, 1)
  spr(0, x, y)
end
`

hello_sheet :: proc() -> []u8 {
	when #exists("../../assets/sprites/rico-sprite-test.png") {
		return #load("../../assets/sprites/rico-sprite-test.png")
	} else {
		return nil
	}
}

hello_cart :: proc(con: ^Console) {
	luabind.unload(&con.game)
	watch_stop(&con.watch)

	cart.clear(con.rom)
	con.rom.mode = .Standard

	if data := hello_sheet(); data != nil {
		_ = rico.load_sheet(con.rom, data)
	}

	delete(con.code)
	con.code = strings.clone(HELLO_CODE)
	delete(con.path)
	con.path = ""

	editors.set_code(&con.ed, con.code)
	con.ed.tokens = luabind.count_tokens(con.code)
}