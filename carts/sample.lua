function _init()
	notes = {45, 57, 69}
end

function _update()
	for i = 1, 3 do
		if btnp(i + 3) then
			sfx(0, -1, notes[i])
		end
	end

	if btnp(7) then
		sfx(-1)
	end
end

function _draw()
	cls(1)
	print("slot 0 at 3 pitches", 8, 8, 5)
	print("a low  b mid  x high  y stop", 8, 24, 4)
end
