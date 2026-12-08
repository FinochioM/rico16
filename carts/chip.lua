function _init()
	local square = {
		0xb0, 0x77, 0x77, 0x77, 0x77, 0x77, 0x77, 0x77, 0x77,
		0xb3, 0x99, 0x99, 0x99, 0x99, 0x99, 0x99, 0x99, 0x99,
	}
	for i = 1, #square do
		spoke(i - 1, square[i])
	end
	sslot(0, 0, 0, 71)

	chords = {
		{name = "c", notes = {36, 48, 52, 55, 60, 64, 67, 72}},
		{name = "am", notes = {33, 45, 48, 52, 57, 60, 64, 69}},
		{name = "f", notes = {29, 41, 45, 48, 53, 57, 60, 65}},
		{name = "g", notes = {31, 43, 47, 50, 55, 59, 62, 67}},
	}
	chord = 1
	t = 0
	held = true
	play()
end

function play()
	local c = chords[chord]
	for v = 0, 7 do
		local pan = -40 + v * 11
		voice(v, 0, c.notes[v + 1], 20, pan)
	end
end

function _update()
	if btnp(4) then
		held = not held
		if not held then voice() end
	end

	t = t + 1
	if t == 58 then
		voice()
	end
	if t >= 60 then
		t = 0
		chord = chord % #chords + 1
		if held then play() end
	end
end

function _draw()
	cls(1)
	print("8 voices, 1 brr square, 32 bytes", 8, 8, 5)
	print("chord " .. chords[chord].name, 8, 24, 4)
	print("a: hold / stop", 8, 40, 3)
	for v = 0, 7 do
		print(chords[chord].notes[v + 1], 8 + v * 24, 64, 4)
	end
end
