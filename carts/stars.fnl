(var x 128)
(var y 112)
(var c 8)
(local stars [])

(fn _init []
  (for [i 1 40]
    (table.insert stars {:x (math.random 0 255) :y (math.random 0 223) :s (math.random 1 3)})))

(fn _update []
  (when (btn 0) (set x (- x 2)))
  (when (btn 1) (set x (+ x 2)))
  (when (btn 2) (set y (- y 2)))
  (when (btn 3) (set y (+ y 2)))
  (when (btnp 4) (set c (+ (% c 15) 1)))
  (each [_ s (ipairs stars)]
    (set s.y (+ s.y s.s))
    (when (> s.y 223) (set s.y 0))))

(fn _draw []
  (cls 0)
  (each [_ s (ipairs stars)]
    (pset s.x s.y 7))
  (circfill x y 8 c)
  (print "fennel on rico-16" 8 8 7))
