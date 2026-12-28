local MAX_TIMERS = 64

local remove = table.remove
local floor, max = math.floor, math.max
local timers = {}
local last_id = 0

local function start(name, seconds, action, again)
  if type(seconds) ~= "number" or type(action) ~= "function" then
    error(name .. " needs seconds and a function", 3)
  end
  if #timers == MAX_TIMERS then
    error("too many timers, " .. MAX_TIMERS .. " at most", 3)
  end

  local frames = max(1, floor(seconds * 60 + 0.5))
  last_id = last_id + 1
  timers[#timers + 1] = {id = last_id, left = frames, frames = frames, action = action, again = again}
  return last_id
end

function after(seconds, action)
  local id = start("after", seconds, action, false)
  return id
end

function every(seconds, action)
  local id = start("every", seconds, action, true)
  return id
end

function cancel(id)
  for i = 1, #timers do
    if timers[i].id == id then
      timers[i].stopped = true
      remove(timers, i)
      return true
    end
  end
  return false
end

return function()
  local due

  for i = 1, #timers do
    local t = timers[i]
    t.left = t.left - 1
    if t.left <= 0 then
      due = due or {}
      due[#due + 1] = t
    end
  end

  if not due then
    return
  end

  for i = 1, #due do
    local t = due[i]
    if not t.stopped then
      if t.again then
        t.left = t.frames
      else
        cancel(t.id)
      end
      t.action()
    end
  end
end