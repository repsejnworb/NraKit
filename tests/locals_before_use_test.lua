-- Every file's local functions and variables are declared before they're used. One used above
-- its `local` line reads a global of that name instead, which in the game is nil ("attempt to
-- call a nil value"), while here unknown globals are do-nothing functions, so other tests miss
-- it (Notify's IsSecret did this). Checked from LuaJIT's bytecode: a global read (GGET) of a
-- name the file also declares as local.

local function Read(path)
	local file = assert(io.open(path, "r"), "can't read " .. path)
	local text = file:read("*a")
	file:close()
	return text
end

-- The Lua files the game loads, in TOC order.
local function Files()
	local files = {}
	for line in Read("NraKit.toc"):gmatch("[^\r\n]+") do
		if line:match("%.lua%s*$") and not line:match("^#") then
			table.insert(files, (line:gsub("\\", "/"):gsub("%s+$", "")))
		end
	end
	return files
end

-- Names declared with `local` anywhere in the file (local function X, local X, Y = ...).
local function Locals(source)
	local names = {}
	for name in source:gmatch("local%s+function%s+([%a_][%w_]*)") do
		names[name] = true
	end
	for list in source:gmatch("local%s+([%a_][%w_%s,]*)[=\n]") do
		for name in list:gmatch("[%a_][%w_]*") do
			if name ~= "function" then
				names[name] = true
			end
		end
	end
	return names
end

-- Globals the file reads, from its bytecode listing.
local function GlobalReads(path)
	local listing = io.popen("luajit -bl " .. path):read("*a")
	local names = {}
	for name in listing:gmatch('GGET%s+%d+%s+%d+%s+;%s+"([^"]+)"') do
		names[name] = true
	end
	return names
end

return {
	enable = {},
	run = function(t)
		t.test("no local is used above its declaration (it would be a nil global in game)", function()
			local checked = 0
			for _, path in ipairs(Files()) do
				local locals = Locals(Read(path))
				for name in pairs(GlobalReads(path)) do
					-- A real global (Lua's select, a WoW function) may also be a local elsewhere.
					t.ok(not locals[name] or rawget(_G, name) ~= nil, string.format("%s: %s is read as a global but declared local (declare it earlier)", path, name))
				end
				checked = checked + 1
			end
			t.ok(checked > 40, "checked every file (" .. checked .. ")")
		end)
	end,
}
