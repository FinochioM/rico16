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

HELLO_FENNEL :: `(var x 120)
(var y 100)

(fn _update []
  (when (btn 0) (set x (- x 1)))
  (when (btn 1) (set x (+ x 1))))

(fn _draw []
  (cls 4)
  (print "hello rico" 106 80 1)
  (spr 0 x y))
`

hello_sheet :: proc() -> []u8 {
	when #exists("../../assets/sprites/rico-sprite-test.png") {
		return #load("../../assets/sprites/rico-sprite-test.png")
	} else {
		return nil
	}
}

hello_cart :: proc(con: ^Console, lang := rico.Lang.Lua) {
	luabind.unload(&con.game)
	watch_stop(&con.watch)

	cart.clear(con.rom)
	con.rom.mode = .Standard
	con.rom.lang = lang

	if data := hello_sheet(); data != nil {
		_ = rico.load_sheet(con.rom, data)
	}

	delete(con.code)
	con.code = strings.clone(HELLO_FENNEL if lang == .Fennel else HELLO_CODE)
	delete(con.path)
	con.path = ""

	editors.set_code(&con.ed, con.code)
	con.ed.tokens = luabind.count_tokens(con.code, lang)
}