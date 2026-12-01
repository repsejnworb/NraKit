-- The "Features at a Glance" overview at the top of README.md: every feature listed once, under
-- its section (as in the NraKit window), linking to its heading. Adding or renaming a feature
-- means adding it there too, with a one-line pitch (or its parts under it).
--
-- .github/CURSEFORGE.md has the same overview with the names in bold instead of links:
-- CurseForge strips heading ids, so links within its page can't work (tested). It must match
-- the README's line for line; a failure prints what to paste.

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

-- The overview's tree (its "- ..." lines, in order) and every heading's anchor.
local function Overview(text)
	local tree, anchors, inOverview = {}, {}, false
	for line in text:gmatch("[^\n]*") do
		local heading = line:match("^#+%s+(.-)%s*$")
		if heading then
			anchors[Anchor(heading)] = true
			inOverview = heading == "Features at a Glance"
		elseif inOverview and line:match("^%s*%- ") then
			table.insert(tree, line)
		end
	end
	return tree, anchors
end

-- { [feature name] = { section, anchor, count, beta } } from the README's tree: "- **Section**",
-- then "  - [Feature](#anchor)..." (and its own "    - part" lines); "*(beta)*" after the link
-- marks a feature in beta.
local function Listed(tree)
	local listed, section = {}, nil
	for _, line in ipairs(tree) do
		section = line:match("^%- %*%*(.-)%*%*%s*$") or section
		local name, anchor, rest = line:match("^  %- %[(.-)%]%(#(.-)%)(.*)")
		if name then
			listed[name] = { section = section, anchor = anchor, count = (listed[name] and listed[name].count or 0) + 1,
				beta = rest:find("^ %*%(beta%)%*") ~= nil }
		end
	end
	return listed
end

return {
	enable = {},
	run = function(t, ns)
		local features, beta = {}, {} -- name -> section; name -> in beta
		for _, section in ipairs(ns:GetSections()) do
			for _, module in ipairs(section.modules) do
				features[module.name] = section.name
				beta[module.name] = module.stage == "beta"
			end
			for _, subsection in ipairs(section.subsections or {}) do
				for _, module in ipairs(subsection.modules) do
					features[module.name] = section.name
					beta[module.name] = module.stage == "beta"
				end
			end
		end
		local readme, anchors = Overview(Read("README.md"))

		t.test("README.md: every feature in the overview, under its section, linking to its heading", function()
			local listed = Listed(readme)
			for name, section in pairs(features) do
				local entry = listed[name]
				t.ok(entry ~= nil, name .. " is listed (add it to Features at a Glance)")
				if entry then
					t.equal(entry.section, section, name .. "'s section")
					t.equal(entry.count, 1, name .. " listed once")
					t.ok(anchors[entry.anchor], name .. " links to a heading (#" .. entry.anchor .. ")")
					t.equal(entry.beta, beta[name] == true, name .. (beta[name] and " is in beta: add \" *(beta)*\" after its link"
						or " isn't in beta (any more): take \"*(beta)*\" off its line"))
				end
			end
			for name in pairs(listed) do
				t.ok(features[name] ~= nil, name .. " is a feature (renamed or removed?)")
			end
		end)

		t.test(".github/CURSEFORGE.md: the README's overview, names in bold instead of links", function()
			local expected = {}
			for index, line in ipairs(readme) do
				expected[index] = (line:gsub("%[(.-)%]%(#[^)]*%)", "**%1**"))
			end
			local curseforge = Overview(Read(".github/CURSEFORGE.md"))
			local same = #curseforge == #expected
			for index = 1, math.max(#curseforge, #expected) do
				if curseforge[index] ~= expected[index] then
					same = false
					t.ok(false, string.format("line %d: expected %q, got %q", index, tostring(expected[index]),
						tostring(curseforge[index])))
					break
				end
			end
			if not same then
				print("\nPaste this as the overview's list in .github/CURSEFORGE.md:\n" .. table.concat(expected, "\n") .. "\n")
			end
			t.ok(same, "matches the README's overview")
		end)
	end,
}
