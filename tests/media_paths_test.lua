-- Every picture NraKit ships (Interface\AddOns\NraKit\...) is named with its extension and is
-- there. Regression: the link on an attached list's header ("...\Media\Link", no ".png") showed
-- nothing in game.

local function Read(path)
	local file = assert(io.open(path, "r"), "can't read " .. path)
	local text = file:read("*a")
	file:close()
	return text
end

return {
	enable = {},
	run = function(t)
		t.test("NraKit's own pictures: with their extension, and there", function()
			local files = {}
			for line in Read("NraKit.toc"):gmatch("[^\r\n]+") do
				if line:match("%.lua%s*$") and not line:match("^#") then
					table.insert(files, (line:gsub("\\", "/"):gsub("%s+$", "")))
				end
			end
			local count = 0
			for _, path in ipairs(files) do
				for media in Read(path):gmatch("Interface\\\\AddOns\\\\NraKit\\\\([^\"]+)\"") do
					count = count + 1
					local file = media:gsub("\\\\", "/")
					t.ok(file:match("%.%a+$") ~= nil, path .. ": " .. media .. " has its extension")
					local handle = io.open(file, "rb")
					t.ok(handle ~= nil, path .. ": " .. file .. " is there")
					if handle then
						handle:close()
					end
				end
			end
			t.ok(count >= 3, "found them (" .. count .. ")")
		end)
	end,
}
