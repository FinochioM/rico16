local remove = table.remove

local function check(list, name)
  if type(list) ~= "table" then
    error(name .. " needs a list, got " .. type(list), 3)
  end
end

function add(list, value)
  check(list, "add")
  list[#list + 1] = value
  return value
end

function del(list, value)
  check(list, "del")
  for i = 1, #list do
    if list[i] == value then
      return remove(list, i)
    end
  end
end

function all(list)
  check(list, "all")
  local i, last = 1, nil
  return function()
    if last ~= nil and list[i] == last then
      i = i + 1
    end
    last = list[i]
    return last
  end
end