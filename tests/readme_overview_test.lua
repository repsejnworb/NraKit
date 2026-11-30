-- The "Features at a Glance" overview at the top of README.md and .github/CURSEFORGE.md: every
-- feature listed once, under its section (as in the NraKit window), linking to its heading.
-- Adding or renaming a feature means adding it there too, with a one-line pitch.

-- GitHub's heading anchors: lower case, punctuation dropped, spaces as hyphens.
local function Anchor(text)
	return (text:lower():gsub("[^%w%s%-_]", ""):gsub("%s", "-"))
end

local function Read(path)
	local file = assert(io.open(path, "r"), "can't read " .. path)
	local text = file:read("*a")
	file:close()
	return text
end

-- { [feature name] = { section, anchor } } from the overview, and the headings' anchors.
local function Parse(text)
	local listed, anchors, section, inOverview = {}, {}, nil, false
	for line in text:gmatch("[^\n]*") do
		local heading = line:match("^#+%s+(.-)%s*$")
		if heading then
			anchors[Anchor(heading)] = true
			inOverview = heading == "Features at a Glance"
		elseif inOverview then
			-- "- **Section**", then "  - [Feature](#anchor)..." (and its own "    - part" lines).
			section = line:match("^%- %*%*(.-)%*%*%s*$") or section
			local name, anchor = line:match("^  %- %[(.-)%]%(#(.-)%)")
			if name then
				listed[name] = { section = section, anchor = anchor, count = (listed[name] and listed[name].count or 0) + 1 }
			end
		end
	end
	return listed, anchors
end

return {
	enable = {},
	run = function(t, ns)
		local features = {} -- name -> section
		for _, section in ipairs(ns:GetSections()) do
			for _, module in ipairs(section.modules) do
				features[module.name] = section.name
			end
			for _, subsection in ipairs(section.subsections or {}) do
				for _, module in ipairs(subsection.modules) do
					features[module.name] = section.name
				end
			end
		end

		for _, path in ipairs({ "README.md", ".github/CURSEFORGE.md" }) do
			t.test(path .. ": every feature in the overview, under its section, linking to its heading", function()
				local listed, anchors = Parse(Read(path))
				for name, section in pairs(features) do
					local entry = listed[name]
					t.ok(entry ~= nil, name .. " is listed (add it to Features at a Glance)")
					if entry then
						t.equal(entry.section, section, name .. "'s section")
						t.equal(entry.count, 1, name .. " listed once")
						t.ok(anchors[entry.anchor], name .. " links to a heading (#" .. entry.anchor .. ")")
					end
				end
				for name in pairs(listed) do
					t.ok(features[name] ~= nil, name .. " is a feature (renamed or removed?)")
				end
			end)
		end
	end,
}
