local _, ns = ...

-- Radial Menus: rings of spells, items, mounts, toys, macros, raid markers and NraKit's own
-- windows. Hold a ring's key, flick the mouse toward a slice and let go to use it; let go
-- without moving to use the ring's tap slice (or, with "Keep a ring open after a tap", the
-- ring stays to be clicked). The editor is RadialMenusWindow.lua, the ring's look
-- RadialMenusRing.lua.
--
-- Using a spell or item is protected, so it all happens in the game's restricted ("secure")
-- code, which works in combat:
--   - each ring with a key has its own secure button (an opener), and the key is an override
--     binding that clicks it: pressing the key is the click's down, letting go its up;
--   - a wrapped OnClick runs before the button's action: on the down it notes where the mouse
--     is and shows the ring's anchor there; on the up it works out the slice from where the
--     mouse went and copies that slice's attributes (type, spell, item...) onto the button,
--     which then does it, as an action button would;
--   - the rings' slices live in the restricted environment (RINGS), written out of combat by
--     Rebuild; changes made in combat wait for it to end;
--   - with Keep Open, a tap shows a full-screen catcher button instead; its click (left: the
--     slice under the mouse; right or Esc: close) works the same way.
-- What you see is insecure (RadialMenusRing.lua), inside the anchor: it reads the same mouse
-- position and highlights the slice the restricted code will pick, with the same maths
-- (radial.Pick, and PICK below).

local module = {
	key = "radialMenus",
	section = "Interface",
	name = "Radial Menus",
	description = "Your own rings of spells, items, mounts, toys and macros: hold a ring's key, flick the mouse toward one and let go to use it. Works in combat. Comes with Target Markers, Trade Skills and Quest Items rings; /nra rings to make your own.",
	default = false,
	stage = "beta",
	debugName = "rings",
	-- The same settings, in the same words, as a ring's own in the ring editor (each ring can
	-- have its own; these are what Default means there).
	options = {
		{
			key = "radialMenusOnTap",
			header = "When You Tap the Key",
			type = "choice",
			name = "On tap",
			description = "Tap a ring's key without moving the mouse: use its tap slice (the gold dot), or keep the ring open to click a slice (the middle is the tap slice; right-click or Esc closes it).",
			default = "slice",
			choices = { { "slice", "Use the Tap Slice" }, { "open", "Keep the Ring Open" } },
		},
		{
			key = "radialMenusAfterUse",
			header = "After Using a Slice",
			type = "choice",
			name = "After use",
			description = "Close the ring, or keep it open to use another (mark three targets in a row); right-click or Esc closes it.",
			default = "close",
			choices = { { "close", "Close the Ring" }, { "open", "Keep the Ring Open" } },
		},
		{
			key = "radialMenusOpenAt",
			header = "While a Ring Is Open",
			type = "choice",
			name = "Opens",
			description = "Where a ring shows: at the mouse, or in the middle of the screen (you still flick from where the mouse is).",
			default = "mouse",
			choices = { { "mouse", "At the Mouse" }, { "center", "In the Middle of the Screen" } },
		},
		{
			key = "radialMenusNumberKeys",
			name = "Number keys use slices",
			description = "1 to 9 and 0 use the ring's first ten slices (numbered on it), instead of your action bar.",
			default = true,
		},
		{
			key = "radialMenusTooltips",
			name = "Show tooltips",
			description = "The tooltip of the slice you point at, beside the ring.",
			default = true,
		},
		{
			key = "radialMenusScale",
			header = "Look",
			type = "number",
			name = "Size",
			description = "How big rings are.",
			default = 100, min = 70, max = 150, step = 5, format = "%d%%",
		},
		{
			key = "radialMenusCooldownNumbers",
			name = "Show cooldown numbers",
			description = "Seconds left on each slice's cooldown, as well as the sweep.",
			default = true,
		},
	},
}

local radial = {}
ns.radial = radial

ns:RegisterDebug("rings", "Radial Menus: rings set up, opened and used, and the OPie import")

local MAX_SLICES = 16
local DEAD_ZONE = 22 -- how far (at 100% size) the mouse moves before a slice counts
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local MARKER_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_%d"
local CLEAR_ICON = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
-- The attributes a slice can give the button that uses it (SecureTemplates.lua's actions).
local ATTRIBUTES = { "type", "spell", "item", "toy", "macro", "macrotext", "marker", "action", "nrakit" }

radial.MAX_SLICES = MAX_SLICES

------------------------------------------------------------------------------
-- Rings: NraKitDB.radialMenusData = { rings = { ring, ... }, nextID, seeded }
-- ring = { id, name, key?, limit? = { class = "WARRIOR" } | { character = "Name Surname" },
--          quick? (the tap slice's index), slices = { slice, ... }, and its own settings (nil: the
--          feature's): openAt, stayOpen, keepOpen, numberKeys, scale }
-- slice = { kind, id?, name?, text?, label?, icon? } (see KINDS)
------------------------------------------------------------------------------

local Changed

local MARKER_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }

local function MarkerName(id)
	if id == 0 then
		return "Clear Marker"
	end
	return _G["RAID_TARGET_" .. id] or MARKER_NAMES[id] or ("Marker " .. id)
end

-- Skull at the top, then round in the game's order; the tap slice clears the marker.
local function TargetMarkers(id)
	local slices = {}
	for _, marker in ipairs({ 8, 7, 6, 5, 4, 3, 2, 1, 0 }) do
		table.insert(slices, { kind = "marker", id = marker })
	end
	return { id = id, name = "Target Markers", slices = slices, quick = #slices }
end

-- Every profession's window (and Disenchant, a campfire): each character sees the ones it knows
-- (radial.Knows), so one ring fits all your characters. Forever's camp skills too.
local TRADE_SKILLS = {
	3273, -- First Aid
	2550, -- Cooking
	818, -- Basic Campfire
	2259, -- Alchemy
	2018, -- Blacksmithing
	7411, -- Enchanting
	13262, -- Disenchant
	4036, -- Engineering
	2108, -- Leatherworking
	3908, -- Tailoring
	2656, -- Smelting
	2580, -- Find Minerals
	2383, -- Find Herbs
	1278068, -- Tanning (camp skinning)
	1278062, -- Gardening (camp herbalism)
	1278067, -- Bait and Tackle (camp fishing)
}

-- Fills itself (radial.FillAuto): the quest items in your bags you can use.
local function QuestItems(id)
	return { id = id, name = "Quest Items", auto = "questItems", slices = {} }
end

local function TradeSkills(id)
	local slices = {}
	for _, spellID in ipairs(TRADE_SKILLS) do
		table.insert(slices, { kind = "spell", id = spellID })
	end
	return { id = id, name = "Trade Skills", slices = slices }
end

local function Data()
	local data = NraKitDB.radialMenusData
	if type(data) ~= "table" then
		data = { rings = {}, nextID = 1 }
		NraKitDB.radialMenusData = data
	end
	if not data.seeded then
		data.seeded = true
		table.insert(data.rings, 1, TargetMarkers(data.nextID))
		data.nextID = data.nextID + 1
	end
	-- Came later: added once, after Target Markers (for those who had rings already too).
	if not data.seededTrades then
		data.seededTrades = true
		table.insert(data.rings, math.min(2, #data.rings + 1), TradeSkills(data.nextID))
		data.nextID = data.nextID + 1
		data.seededFind = true
	end
	-- The Quest Items ring came later still: after Trade Skills.
	if not data.seededQuest then
		data.seededQuest = true
		table.insert(data.rings, math.min(3, #data.rings + 1), QuestItems(data.nextID))
		data.nextID = data.nextID + 1
	end
	-- Find Minerals and Find Herbs came after the first Trade Skills rings: after Smelting.
	if not data.seededFind then
		data.seededFind = true
		for _, ring in ipairs(data.rings) do
			local smelting, has
			for index, slice in ipairs(ring.slices) do
				smelting = smelting or (slice.kind == "spell" and slice.id == 2656 and index)
				has = has or (slice.kind == "spell" and (slice.id == 2580 or slice.id == 2383))
			end
			if ring.name == "Trade Skills" and smelting and not has and #ring.slices + 2 <= MAX_SLICES then
				table.insert(ring.slices, smelting + 1, { kind = "spell", id = 2383 })
				table.insert(ring.slices, smelting + 1, { kind = "spell", id = 2580 })
				if ring.quick and ring.quick > smelting then
					ring.quick = ring.quick + 2
				end
			end
		end
	end
	return data
end

function radial.Rings()
	return Data().rings
end

function radial.Find(id)
	for index, ring in ipairs(radial.Rings()) do
		if ring.id == id then
			return ring, index
		end
	end
end

-- A new, empty ring (named "New Ring", "New Ring 2"...).
function radial.NewRing(name)
	local data = Data()
	if not name then
		local taken = {}
		for _, ring in ipairs(data.rings) do
			taken[ring.name] = true
		end
		name = "New Ring"
		local number = 2
		while taken[name] do
			name = "New Ring " .. number
			number = number + 1
		end
	end
	local ring = { id = data.nextID, name = name, slices = {} }
	data.nextID = data.nextID + 1
	table.insert(data.rings, ring)
	Changed()
	return ring
end

-- Takes a slice out (the tap slice stays the same slice, or none).
local function DropSlice(ring, index)
	table.remove(ring.slices, index)
	if ring.quick == index then
		ring.quick = nil
	elseif ring.quick and ring.quick > index then
		ring.quick = ring.quick - 1
	end
end

-- The ring goes, and so do the slices in other rings that opened it.
local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, each in pairs(value) do
		copy[key] = Copy(each)
	end
	return copy
end

-- A copy of the ring ("Target Markers Copy"), without its key.
function radial.DuplicateRing(ring)
	local data = Data()
	local copy = Copy(ring)
	copy.id, copy.key = data.nextID, nil
	data.nextID = data.nextID + 1
	local taken = {}
	for _, each in ipairs(data.rings) do
		taken[each.name] = true
	end
	local name, number = ring.name .. " Copy", 2
	while taken[name] do
		name = ("%s Copy %d"):format(ring.name, number)
		number = number + 1
	end
	copy.name = name
	local _, index = radial.Find(ring.id)
	table.insert(data.rings, (index or #data.rings) + 1, copy)
	Changed()
	return copy
end

function radial.DeleteRing(id)
	local _, index = radial.Find(id)
	if not index then
		return
	end
	table.remove(radial.Rings(), index)
	for _, ring in ipairs(radial.Rings()) do
		for slice = #ring.slices, 1, -1 do
			if ring.slices[slice].kind == "ring" and ring.slices[slice].id == id then
				DropSlice(ring, slice)
			end
		end
	end
	Changed()
end

function radial.AddSlice(ring, slice)
	if #ring.slices >= MAX_SLICES then
		return false
	end
	table.insert(ring.slices, slice)
	Changed()
	return true
end

function radial.RemoveSlice(ring, index)
	DropSlice(ring, index)
	Changed()
end

-- Moves a slice to another place round the ring; the tap slice stays the same slice.
function radial.MoveSlice(ring, from, to)
	if from == to or not ring.slices[from] or not ring.slices[to] then
		return
	end
	local quick = ring.quick and ring.slices[ring.quick]
	local slice = table.remove(ring.slices, from)
	table.insert(ring.slices, to, slice)
	if quick then
		for index, each in ipairs(ring.slices) do
			if each == quick then
				ring.quick = index
			end
		end
	end
	Changed()
end

function radial.SetTapSlice(ring, index)
	ring.quick = index
	Changed()
end

function radial.SetKey(ring, key)
	ring.key = key
	Changed()
end

function radial.Rename(ring, name)
	ring.name = name
	Changed()
end

function radial.SetLimit(ring, limit)
	ring.limit = limit
	Changed()
end

-- The ring with this key (not `except`).
function radial.KeyOwner(key, except)
	for _, ring in ipairs(radial.Rings()) do
		if ring.key == key and ring ~= except then
			return ring
		end
	end
end

-- Whether this character gets the ring.
function radial.ForMe(ring)
	local limit = ring.limit
	if not limit then
		return true
	end
	if limit.class then
		local _, class = UnitClass("player")
		return limit.class == class
	end
	if limit.character then
		return limit.character == ns:PlayerName()
	end
	return true
end

------------------------------------------------------------------------------
-- Slices: what they are, look like and do.
------------------------------------------------------------------------------

local function SpellName(id)
	return id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
end

local function SpellIcon(id)
	return id and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
end

local function MountInfo(spellID)
	if type(C_MountJournal) ~= "table" or not C_MountJournal.GetMountFromSpell then
		return
	end
	local mountID = C_MountJournal.GetMountFromSpell(spellID)
	if mountID then
		return C_MountJournal.GetMountInfoByID(mountID)
	end
end

-- A Macro Text slice's picture: the first spell or item it casts or uses.
local function MacroTextIcon(text)
	local line = type(text) == "string" and text:match("^%s*/[cu][as][se]t?%s+([^\n]+)")
	if not line then
		return QUESTION
	end
	line = line:gsub("%b[]", ""):match("^%s*([^;]-)%s*$") or ""
	return SpellIcon(line) or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(line)) or QUESTION
end

-- Each kind: Name(slice), Icon(slice), Attributes(slice) -> { type, ... }.
local KINDS = {
	spell = {
		label = "Spell",
		Name = function(slice)
			return SpellName(slice.id) or slice.name
		end,
		Icon = function(slice)
			return SpellIcon(slice.id) or SpellIcon(slice.name)
		end,
		-- By name: the old ranked spells cast their highest rank.
		Attributes = function(slice)
			return { type = "spell", spell = SpellName(slice.id) or slice.name or slice.id }
		end,
	},
	item = {
		label = "Item",
		Name = function(slice)
			return C_Item.GetItemNameByID(slice.id) or slice.name
		end,
		Icon = function(slice)
			return C_Item.GetItemIconByID and C_Item.GetItemIconByID(slice.id)
		end,
		Attributes = function(slice)
			return { type = "item", item = "item:" .. slice.id }
		end,
	},
	mount = {
		label = "Mount",
		Name = function(slice)
			return (MountInfo(slice.id)) or SpellName(slice.id) or slice.name
		end,
		Icon = function(slice)
			local _, _, icon = MountInfo(slice.id)
			return icon or SpellIcon(slice.id)
		end,
		Attributes = function(slice)
			return { type = "spell", spell = slice.id }
		end,
	},
	toy = {
		label = "Toy",
		Name = function(slice)
			local _, name = C_ToyBox and C_ToyBox.GetToyInfo and C_ToyBox.GetToyInfo(slice.id)
			return name or C_Item.GetItemNameByID(slice.id) or slice.name
		end,
		Icon = function(slice)
			local _, _, icon = C_ToyBox and C_ToyBox.GetToyInfo and C_ToyBox.GetToyInfo(slice.id)
			return icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(slice.id))
		end,
		Attributes = function(slice)
			return { type = "toy", toy = slice.id }
		end,
	},
	macro = {
		label = "Macro",
		Name = function(slice)
			return slice.name
		end,
		Icon = function(slice)
			local _, icon = GetMacroInfo(slice.name)
			return icon
		end,
		Attributes = function(slice)
			return { type = "macro", macro = slice.name }
		end,
	},
	macrotext = {
		label = "Macro Text",
		Name = function(slice)
			return slice.label or (slice.text or ""):match("^[^\n]*")
		end,
		Icon = function(slice)
			return MacroTextIcon(slice.text)
		end,
		Attributes = function(slice)
			return { type = "macro", macrotext = slice.text }
		end,
	},
	marker = {
		label = "Raid Marker",
		Name = function(slice)
			return MarkerName(slice.id)
		end,
		Icon = function(slice)
			return slice.id == 0 and CLEAR_ICON or MARKER_ICON:format(slice.id)
		end,
		-- Pointing at a marked target with its marker takes it off again.
		Attributes = function(slice)
			if slice.id == 0 then
				return { type = "raidtarget", action = "clear" }
			end
			return { type = "raidtarget", action = "toggle", marker = slice.id }
		end,
	},
	-- Another of your rings: letting go on it opens that ring in its place, to click.
	ring = {
		label = "Ring",
		Name = function(slice)
			local ring = radial.Find(slice.id)
			return ring and ring.name or "Deleted ring"
		end,
		Icon = function(slice)
			local ring = radial.Find(slice.id)
			local first = ring and ring.slices[1]
			if first and first.kind ~= "ring" then
				local _, icon = radial.Describe(first)
				return icon
			end
			return QUESTION
		end,
		Attributes = function()
			return {} -- the ring it opens is set up with the rings (SetupSnippet)
		end,
	},
	nrakit = {
		label = "NraKit",
		Name = function(slice)
			local action = radial.Action(slice.id)
			return action and action.label or slice.id
		end,
		Icon = function(slice)
			local action = radial.Action(slice.id)
			return action and action.icon or "Interface\\AddOns\\NraKit\\Media\\Icon.png"
		end,
		Attributes = function(slice)
			return { type = "nrakit", nrakit = slice.id }
		end,
	},
}
radial.KINDS = KINDS

-- Name, icon (a label and icon of its own win).
function radial.Describe(slice)
	local kind = KINDS[slice.kind]
	if not kind then
		return slice.label or "?", slice.icon or QUESTION
	end
	return slice.label or kind.Name(slice) or "?", slice.icon or kind.Icon(slice) or QUESTION
end

function radial.Attributes(slice)
	local kind = KINDS[slice.kind]
	return kind and kind.Attributes(slice)
end

------------------------------------------------------------------------------
-- Show Only: a slice can show only in combat, in a group, mounted... (slice.show = { [group key]
-- = condition }), or for an OPie ring, with OPie's own condition text (slice.showText). Both are
-- macro conditionals, checked each time the ring opens.
------------------------------------------------------------------------------

radial.CONDITIONS = {
	{ key = "combat", { "combat", "In Combat" }, { "nocombat", "Out of Combat" } },
	{ key = "group", { "group", "In a Group" }, { "nogroup", "Solo" } },
	{ key = "mounted", { "mounted", "Mounted" }, { "nomounted", "Not Mounted" } },
	{ key = "place", { "indoors", "Indoors" }, { "outdoors", "Outdoors" } },
}

-- "[combat,nogroup]", or nil: always shows.
function radial.ConditionText(slice)
	if type(slice.showText) == "string" and slice.showText ~= "" then
		return slice.showText
	end
	local parts = {}
	for _, group in ipairs(radial.CONDITIONS) do
		local value = type(slice.show) == "table" and slice.show[group.key]
		if value then
			table.insert(parts, value)
		end
	end
	return #parts > 0 and "[" .. table.concat(parts, ",") .. "]" or nil
end

-- "in combat, solo" (nil: always).
function radial.ConditionWords(slice)
	if type(slice.showText) == "string" and slice.showText ~= "" then
		return slice.showText
	end
	local words = {}
	for _, group in ipairs(radial.CONDITIONS) do
		local value = type(slice.show) == "table" and slice.show[group.key]
		for _, choice in ipairs(group) do
			if choice[1] == value then
				table.insert(words, choice[2]:lower())
			end
		end
	end
	return #words > 0 and table.concat(words, ", ") or nil
end

-- Whether it shows now (as the restricted code decides when the ring opens).
-- Your spells: { name, icon, id }, not passive ones: the spellbook's, and your professions'
-- (Blacksmithing, Smelting, Find Minerals...), which the spellbook's tabs leave out (they're in
-- the professions book, GetProfessions).
function radial.SpellbookSpells()
	local spells, seen = {}, {}
	if type(C_SpellBook) ~= "table" or not C_SpellBook.GetSpellBookItemInfo then
		return spells
	end
	local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
	local function Add(index)
		local item = C_SpellBook.GetSpellBookItemInfo(index, bank)
		if item and item.name and not item.isPassive and item.spellID and not seen[item.spellID] then
			seen[item.spellID] = true
			table.insert(spells, { name = item.name, icon = item.iconID, id = item.spellID })
		end
	end
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetNumSpellBookSkillLines() or 0 do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info and not info.shouldHide then
			for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				Add(index)
			end
		end
	end
	if GetProfessions and GetProfessionInfo then
		for _, profession in pairs({ GetProfessions() }) do
			local _, _, _, _, numSpells, spellOffset = GetProfessionInfo(profession)
			for index = 1, numSpells or 0 do
				Add(spellOffset + index)
			end
		end
	end
	return spells
end

-- Whether this character has it: a spell it knows (any rank: by name in its spellbook). Other
-- kinds: yes. A spell it doesn't know is left out of the ring.
function radial.Knows(slice, known)
	if slice.kind ~= "spell" then
		return true
	end
	if slice.id and IsPlayerSpell and IsPlayerSpell(slice.id) then
		return true
	end
	local name = SpellName(slice.id) or slice.name
	if not name then
		return false
	end
	if not known then
		known = {}
		for _, spell in ipairs(radial.SpellbookSpells()) do
			known[spell.name] = true
		end
	end
	return known[name] == true
end

function radial.Shows(slice)
	if not radial.Knows(slice) then
		return false
	end
	local condition = radial.ConditionText(slice)
	if not condition then
		return true
	end
	local result = SecureCmdOptionParse(condition)
	return result ~= nil and result ~= "hide"
end

-- The slices of `ring` that show now, by index.
function radial.VisibleOrder(ring)
	local order = {}
	for index, slice in ipairs(ring.slices) do
		if radial.Shows(slice) then
			table.insert(order, index)
		end
	end
	return order
end

-- Seconds left on its cooldown: start, duration (nil: none, or the game keeps it secret).
function radial.Cooldown(slice)
	local start, duration
	if slice.kind == "spell" or slice.kind == "mount" then
		local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(slice.id or slice.name)
		if info and info.isActive ~= false then
			start, duration = info.startTime, info.duration
		end
	elseif slice.kind == "item" or slice.kind == "toy" then
		start, duration = C_Item.GetItemCooldown(slice.id)
	end
	if start == nil or duration == nil or (issecretvalue and (issecretvalue(start) or issecretvalue(duration))) then
		return nil
	end
	if duration <= 1.5 then
		return nil -- the global cooldown
	end
	return start, duration
end

-- Why it can't be used on your target now, as action bars show it: "range" (out of range),
-- "power" (short of mana, rage...), or nil. Items' range only out of combat (the game keeps it
-- then); a secret answer counts as fine.
function radial.Reach(slice)
	local function Plain(value)
		return not (issecretvalue and issecretvalue(value))
	end
	if slice.kind == "spell" and C_Spell then
		local spell = slice.id or slice.name
		if C_Spell.IsSpellUsable then
			local _, noPower = C_Spell.IsSpellUsable(spell)
			if Plain(noPower) and noPower == true then
				return "power"
			end
		end
		if C_Spell.IsSpellInRange and UnitExists("target") then
			local inRange = C_Spell.IsSpellInRange(spell, "target")
			if Plain(inRange) and inRange == false then
				return "range"
			end
		end
	elseif slice.kind == "item" and C_Item.IsItemInRange and UnitExists("target") and not InCombatLockdown() then
		local inRange = C_Item.IsItemInRange(slice.id, "target")
		if Plain(inRange) and inRange == false then
			return "range"
		end
	end
end

-- How many you carry (items only).
function radial.Count(slice)
	if slice.kind == "item" then
		return C_Item.GetItemCount(slice.id) or 0
	end
end

-- Whether it can be used now (false only when the game says so plainly).
function radial.Usable(slice)
	if slice.kind == "item" then
		return (C_Item.GetItemCount(slice.id) or 0) > 0
	elseif slice.kind == "spell" and C_Spell and C_Spell.IsSpellUsable then
		local usable = C_Spell.IsSpellUsable(slice.id or slice.name)
		if issecretvalue and issecretvalue(usable) then
			return true
		end
		return usable ~= false
	end
	return true
end

------------------------------------------------------------------------------
-- NraKit's own things on a slice: its windows (the tabs of features you have on) and Settings.
------------------------------------------------------------------------------

local NRAKIT_ICON = "Interface\\AddOns\\NraKit\\Media\\Icon.png"

function radial.Actions()
	local actions = {}
	for _, tab in ipairs(ns.UI.GetTabs(true)) do
		table.insert(actions, { key = "tab:" .. tab.key, label = tab.menuLabel or tab.label, icon = NRAKIT_ICON,
			run = tab.open })
	end
	table.insert(actions, { key = "settings", label = "NraKit Settings", icon = NRAKIT_ICON, run = function()
		ns:OpenSettings()
	end })
	return actions
end

function radial.Action(key)
	for _, action in ipairs(radial.Actions()) do
		if action.key == key then
			return action
		end
	end
	-- A tab whose feature is off now: still its name.
	local tabKey = type(key) == "string" and key:match("^tab:(.+)")
	for _, tab in ipairs(tabKey and ns.UI.GetTabs(false) or {}) do
		if tab.key == tabKey then
			return { key = key, label = tab.menuLabel or tab.label, icon = NRAKIT_ICON, run = tab.open }
		end
	end
end

-- The insecure part of a "nrakit" slice: the secure button calls it (SecureTemplates.lua
-- looks up an unknown type as a function on the button).
local function RunAction(button)
	local key = button:GetAttribute("nrakit")
	local action = radial.Action(key)
	ns:Debug("rings", "NraKit action %s", tostring(key))
	if action and action.run then
		action.run()
	end
end

------------------------------------------------------------------------------
-- Which slice the mouse points at: 0 for the middle (within `dead`), else 1..count, the
-- first at the top and on clockwise. The restricted code does the same (PICK).
------------------------------------------------------------------------------

function radial.Pick(dx, dy, count, dead)
	if count < 1 or dx * dx + dy * dy < dead * dead then
		return 0
	end
	local angle = (90 - math.deg(math.atan2(dy, dx))) % 360
	return math.floor(angle * count / 360 + 0.5) % count + 1
end

-- Where slice `index` of `count` sits, as an angle (radians, counterclockwise from the right).
function radial.Angle(index, count)
	return math.rad(90 - (index - 1) * 360 / count)
end

------------------------------------------------------------------------------
-- How a ring opens and looks: its own setting (ring.openAt, ring.stayOpen, ring.scale), or the
-- feature's (Settings) while it has none.
------------------------------------------------------------------------------

function radial.OpenAt(ring)
	return ring and ring.openAt or ns:GetValue("radialMenusOpenAt") or "mouse"
end

function radial.StaysOpen(ring)
	if ring and ring.stayOpen ~= nil then
		return ring.stayOpen
	end
	return ns:GetValue("radialMenusOnTap") == "open"
end

-- After using a slice: stays open for the next (Target Markers: mark three in a row).
function radial.KeepsOpen(ring)
	if ring and ring.keepOpen ~= nil then
		return ring.keepOpen
	end
	return ns:GetValue("radialMenusAfterUse") == "open"
end

-- While it's open, 1-9 and 0 use its first ten slices.
function radial.NumberKeys(ring)
	if ring and ring.numberKeys ~= nil then
		return ring.numberKeys
	end
	return ns:GetValue("radialMenusNumberKeys") ~= false
end

-- Its size in percent.
function radial.Scale(ring)
	return ring and ring.scale or ns:GetValue("radialMenusScale") or 100
end

-- One of the ring's own settings (nil: the feature's again).
function radial.SetRingOption(ring, key, value)
	ring[key] = value
	Changed()
end

function radial.DeadZone(ring)
	return DEAD_ZONE * radial.Scale(ring) / 100
end

------------------------------------------------------------------------------
-- The restricted code.
------------------------------------------------------------------------------

-- Closes whatever ring is open: the catcher and the number keys go too.
local CLOSE = [[
	STAYING = false
	OPEN = nil
	CATCHER:Hide()
	CATCHER:ClearBindings()
	ANCHOR:ClearBindings()
	ANCHOR:Hide()
]]

-- The open ring waits for a click (the catcher takes it; Esc closes).
local STAY_OPEN = [[
	STAYING = true
	CATCHER:Show()
	CATCHER:SetBindingClick(true, "ESCAPE", CATCHER, "RightButton")
]]

-- Which slices show now: those without Show Only, and those whose conditions (macro
-- conditionals, "[combat,nogroup]") fit. VIS: their indexes in order, VN: how many, VSET: which.
-- The anchor gets the ring and the list ("1,3,4,") for the look, and is shown (again: a ring
-- inside a ring opens in its place). With number keys on, 1-9 and 0 use the first ten shown.
local SHOW = [[
	do
		local shown = RINGS[OPEN]
		VIS, VSET, VN = newtable(), newtable(), 0
		local list = ""
		for j = 1, shown.n do
			local condition = shown[j].show
			local result = condition and SecureCmdOptionParse(condition)
			if not shown[j].off and (not condition or (result ~= nil and result ~= "hide")) then
				VN = VN + 1
				VIS[VN] = j
				VSET[j] = true
				list = list .. j .. ","
			end
		end
		ANCHOR:ClearBindings()
		if shown.numbers then
			for k = 1, math.min(VN, 10) do
				ANCHOR:SetBindingClick(true, k == 10 and "0" or tostring(k), CATCHER, "Slice" .. k)
			end
		end
		ANCHOR:SetAttribute("nrakit-ring", OPEN)
		ANCHOR:SetAttribute("nrakit-visible", list)
		ANCHOR:Hide()
		ANCHOR:Show()
	end
]]

-- `index` from the mouse: a slice's index in the ring (stays 0: the middle); needs OX, OY, VIS.
local PICK = [[
	local x, y = STAGE:GetMousePosition()
	if x and VN > 0 then
		local dx, dy = x * STAGE:GetWidth() - OX, y * STAGE:GetHeight() - OY
		if dx * dx + dy * dy >= ring.dead * ring.dead then
			local angle = (90 - math.deg(math.atan2(dy, dx))) % 360
			index = VIS[math.floor(angle * VN / 360 + 0.5) % VN + 1]
		end
	end
]]

-- The middle: the tap slice, if it shows now.
local QUICK = [[
	if index == 0 and ring.quick and VSET[ring.quick] then
		index = ring.quick
	end
]]

-- After using a slice: the ring closes, or (Keep Open After Use) waits for the next click.
local AFTER_USE = [[
	if ring.keep and index > 0 then
		if not STAYING then
]] .. STAY_OPEN .. [[
		end
	else
]] .. CLOSE .. [[
	end
]]

-- The slice onto the clicked button (self): a ring inside the ring opens in its place, kept
-- open to be clicked; anything else's attributes go on the button, which then does it (as a
-- left click: a number key's click is "Slice3").
local APPLY = { [[
	local slice = ring[index]
	if slice and slice.ring then
		OPEN = slice.ring
]] .. SHOW .. STAY_OPEN .. [[
		return false
	end
]] }
for _, name in ipairs(ATTRIBUTES) do
	table.insert(APPLY, ("\tself:SetAttribute(%q, slice and slice[%q])\n"):format(name, name))
end
table.insert(APPLY, "\tif not slice then\n\t\treturn false\n\tend\n\treturn \"LeftButton\"\n")
APPLY = table.concat(APPLY)

-- An opener (self) was clicked: its key went down or came up.
local OPENER = [[
	local i = self:GetAttribute("nrakit-ring")
	local ring = RINGS[i]
	if down then
		if OPEN then
			-- Its key again while it waits for a click: closed.
			local again = STAYING and ROOT == i
]] .. CLOSE .. [[
			if again then
				return false
			end
		end
		if not ring then
			return false
		end
		local x, y = STAGE:GetMousePosition()
		if not x then
			return false
		end
		OX, OY, OPEN, ROOT = x * STAGE:GetWidth(), y * STAGE:GetHeight(), i, i
		ANCHOR:SetAttribute("nrakit-x", OX)
		ANCHOR:SetAttribute("nrakit-y", OY)
		ANCHOR:ClearAllPoints()
		if ring.center then
			ANCHOR:SetPoint("CENTER", STAGE, "CENTER", 0, 0)
		else
			ANCHOR:SetPoint("CENTER", STAGE, "BOTTOMLEFT", OX, OY)
		end
]] .. SHOW .. [[
		return false
	end
	if OPEN ~= i or not ring or STAYING then
		return false
	end
	local index = 0
]] .. PICK .. [[
	if index == 0 and ring.stay then
]] .. STAY_OPEN .. [[
		return false
	end
]] .. QUICK .. AFTER_USE .. APPLY

-- The catcher (self) was clicked: the mouse on a ring waiting for a click (left uses, anything
-- else closes), or a number key on any open ring ("Slice3": the third slice shown).
local CATCHER_CLICK = [[
	local ring = OPEN and RINGS[OPEN]
	local number = strmatch(button or "", "^Slice(%d+)$")
	if not ring or (button ~= "LeftButton" and not number) or (not number and not STAYING) then
]] .. CLOSE .. [[
		return false
	end
	local index = 0
	if number then
		index = VIS[tonumber(number)] or 0
		if index == 0 then
			return false
		end
	else
]] .. PICK .. QUICK .. [[
	end
]] .. AFTER_USE .. APPLY

local INIT = [[
	STAGE = self:GetFrameRef("stage")
	ANCHOR = self:GetFrameRef("anchor")
	CATCHER = self:GetFrameRef("catcher")
	RINGS = newtable()
	VN = 0
]]

local function Quote(value)
	if type(value) == "string" then
		return ("%q"):format(value)
	end
	return tostring(value)
end

-- The rings (`loaded`, in RINGS order) as restricted code to run on the header.
function radial.SetupSnippet(loaded)
	local lines = {
		"RINGS = newtable()",
		"STAYING, OPEN = false, nil",
		"local ring, slice",
	}
	local place, known = {}, {}
	for index, ring in ipairs(loaded) do
		place[ring.id] = index
	end
	for _, spell in ipairs(radial.SpellbookSpells()) do
		known[spell.name] = true
	end
	for index, ring in ipairs(loaded) do
		table.insert(lines, ("ring = newtable() RINGS[%d] = ring ring.n = %d ring.quick = %s"):format(index,
			#ring.slices, ring.quick and ring.slices[ring.quick] and tostring(ring.quick) or "nil"))
		table.insert(lines, ("ring.dead = %s ring.stay = %s ring.center = %s ring.keep = %s ring.numbers = %s"):format(
			Quote(radial.DeadZone(ring)), Quote(radial.StaysOpen(ring)), Quote(radial.OpenAt(ring) == "center"),
			Quote(radial.KeepsOpen(ring)), Quote(radial.NumberKeys(ring))))
		for sliceIndex, slice in ipairs(ring.slices) do
			local parts = { ("slice = newtable() ring[%d] = slice"):format(sliceIndex) }
			for name, value in pairs(radial.Attributes(slice) or {}) do
				table.insert(parts, ("slice[%q] = %s"):format(name, Quote(value)))
			end
			if slice.kind == "ring" and place[slice.id] then
				table.insert(parts, ("slice.ring = %d"):format(place[slice.id]))
			end
			local condition = radial.ConditionText(slice)
			if condition then
				table.insert(parts, ("slice.show = %s"):format(Quote(condition)))
			end
			if not radial.Knows(slice, known) then
				table.insert(parts, "slice.off = true")
				ns:Debug("rings", "%s: %s isn't known here, left out", ring.name, tostring(SpellName(slice.id) or slice.name))
			end
			table.insert(lines, table.concat(parts, " "))
		end
	end
	return table.concat(lines, "\n")
end

radial.snippets = { INIT = INIT, OPENER = OPENER, CATCHER = CATCHER_CLICK }

------------------------------------------------------------------------------
-- The secure frames.
------------------------------------------------------------------------------

local header, stage, anchor, catcher
local openers = {}
radial.active = {} -- the rings set up, in RINGS order (with a key or not: rings open rings)
local pending -- a rebuild waiting for combat to end

local function CreateSecureFrames()
	header = CreateFrame("Frame", "NraKitRingHeader", UIParent, "SecureHandlerBaseTemplate")
	-- The whole screen: the mouse's position is measured on it.
	stage = CreateFrame("Frame", "NraKitRingStage", UIParent, "SecureHandlerBaseTemplate")
	stage:SetAllPoints(UIParent)
	-- Where the ring shows (its look is an insecure frame inside it).
	anchor = CreateFrame("Frame", "NraKitRingAnchor", stage, "SecureHandlerBaseTemplate")
	anchor:SetSize(1, 1)
	anchor:SetPoint("CENTER")
	anchor:SetFrameStrata("FULLSCREEN_DIALOG")
	anchor:Hide()
	-- Catches the click while a ring is kept open.
	catcher = CreateFrame("Button", "NraKitRingCatcher", stage, "SecureActionButtonTemplate")
	catcher:SetAllPoints(stage)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:RegisterForClicks("AnyUp")
	catcher:SetAttribute("useOnKeyDown", false)
	catcher:Hide()
	catcher.nrakit = RunAction
	SecureHandlerWrapScript(catcher, "OnClick", header, CATCHER_CLICK)

	SecureHandlerSetFrameRef(header, "stage", stage)
	SecureHandlerSetFrameRef(header, "anchor", anchor)
	SecureHandlerSetFrameRef(header, "catcher", catcher)
	SecureHandlerExecute(header, INIT)
	radial.anchor, radial.catcher = anchor, catcher
end

local function Opener(index)
	local opener = openers[index]
	if not opener then
		opener = CreateFrame("Button", "NraKitRing" .. index, UIParent, "SecureActionButtonTemplate")
		opener:RegisterForClicks("AnyDown", "AnyUp")
		-- The action happens when the key comes up (the slice is picked then).
		opener:SetAttribute("useOnKeyDown", false)
		opener.nrakit = RunAction
		SecureHandlerWrapScript(opener, "OnClick", header, OPENER)
		openers[index] = opener
	end
	return opener
end

-- The rings' slices and keys into the secure frames (out of combat only: later otherwise).
local function Rebuild()
	if not header then
		return
	end
	if InCombatLockdown() then
		pending = true
		ns:Debug("rings", "Rebuild waits for combat to end")
		return
	end
	pending = false
	local active = {}
	if ns:IsModuleEnabled(module.key) then
		for _, ring in ipairs(radial.Rings()) do
			-- A ring that fills itself is set up empty too (it says so when opened).
			if (#ring.slices > 0 or ring.auto) and radial.ForMe(ring) then
				table.insert(active, ring)
			end
		end
	end
	radial.active = active
	for _, opener in ipairs(openers) do
		ClearOverrideBindings(opener)
		opener:SetAttribute("type", nil)
		opener:SetAttribute("nrakit-ring", nil)
	end
	-- An opener for each ring with a key.
	local count = 0
	for index, ring in ipairs(active) do
		if ring.key then
			count = count + 1
			local opener = Opener(count)
			opener:SetAttribute("nrakit-ring", index)
			SetOverrideBindingClick(opener, false, ring.key, opener:GetName(), "LeftButton")
			ns:Debug("rings", "Ring %d %s on %s, %d slices", index, ring.name, ring.key, #ring.slices)
		end
	end
	SecureHandlerExecute(header, radial.SetupSnippet(active))
	if radial.onRebuilt then
		radial.onRebuilt()
	end
end
radial.Rebuild = Rebuild

function radial.IsPending()
	return pending == true
end

-- Something about the rings changed: into the secure frames, and the editor redraws.
Changed = function()
	Rebuild()
	if radial.onChanged then
		radial.onChanged()
	end
end
radial.Changed = Changed

------------------------------------------------------------------------------
-- Rings that fill themselves (ring.auto): their slices are made here, out of combat; in combat
-- they stay as they were until it ends (the secure frames can't change then).
------------------------------------------------------------------------------

-- The quest items in your bags you can use (they have a Use), and items that start a quest,
-- then the item buttons the quest log has for your quests (as the objective tracker shows).
function radial.QuestItemSlices()
	local slices, seen = {}, {}
	local function Add(itemID)
		if itemID and not seen[itemID] and #slices < MAX_SLICES then
			seen[itemID] = true
			table.insert(slices, { kind = "item", id = itemID })
		end
	end
	for bag = 0, (NUM_BAG_SLOTS or 4) + (NUM_REAGENTBAG_SLOTS or 0) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local quest = info and C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
			if quest and ((quest.isQuestItem and C_Item.GetItemSpell(info.itemID)) or (quest.questID and not quest.isActive)) then
				Add(info.itemID)
			end
		end
	end
	if GetQuestLogSpecialItemInfo and C_QuestLog.GetNumQuestLogEntries then
		for index = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
			local link = GetQuestLogSpecialItemInfo(index)
			Add(type(link) == "string" and tonumber(link:match("item:(%d+)")))
		end
	end
	return slices
end

local AUTO = { questItems = radial.QuestItemSlices }
radial.AUTO = AUTO

local function Signature(slices)
	local ids = {}
	for _, slice in ipairs(slices) do
		table.insert(ids, slice.id)
	end
	return table.concat(ids, ",")
end

-- Refills the rings that fill themselves; true if one changed.
function radial.FillAuto()
	local changed = false
	for _, ring in ipairs(radial.Rings()) do
		local fill = ring.auto and AUTO[ring.auto]
		if fill then
			local slices = fill()
			if Signature(slices) ~= Signature(ring.slices) then
				ring.slices = slices
				if ring.quick and not slices[ring.quick] then
					ring.quick = nil
				end
				changed = true
			end
		end
	end
	return changed
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if radial.FillAuto() or pending then
			Changed()
		end
	elseif event == "BAG_UPDATE_DELAYED" or event == "QUEST_LOG_UPDATE" then
		-- Looted or handed in: the quest items again (only if they changed: this comes often).
		if not ns:IsModuleEnabled(module.key) then
			return
		end
		if InCombatLockdown() then
			pending = true
		elseif radial.FillAuto() then
			Changed()
		end
	else
		-- Spells learned, a new specialization: the slices' names (highest ranks) again.
		Rebuild()
	end
end)

------------------------------------------------------------------------------
-- Keys
------------------------------------------------------------------------------

-- A key as it reads on a keycap: "ALT-Q" -> "Alt + Q", "BUTTON4" -> "Mouse 4".
local KEY_NAMES = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", META = "Cmd", BUTTON3 = "Middle Mouse",
	BUTTON4 = "Mouse 4", BUTTON5 = "Mouse 5" }

function radial.KeyText(key)
	if not key then
		return "No Key"
	end
	local parts, rest = {}, key
	while true do
		local modifier, after = rest:match("^(%u+)%-(.+)$")
		if not modifier or not (modifier == "ALT" or modifier == "CTRL" or modifier == "SHIFT" or modifier == "META") then
			break
		end
		table.insert(parts, KEY_NAMES[modifier])
		rest = after
	end
	local base = KEY_NAMES[rest]
	if not base and GetBindingText then
		base = GetBindingText(rest)
	end
	if type(base) ~= "string" or base == "" then
		base = rest
	end
	table.insert(parts, #base == 1 and base:upper() or base)
	return table.concat(parts, " + ")
end

-- What the key does in the game's own bindings (its name), if anything.
function radial.KeyBinding(key)
	local action = key and GetBindingAction and GetBindingAction(key)
	if type(action) ~= "string" or action == "" then
		return nil
	end
	local name = GetBindingName and GetBindingName(action)
	return type(name) == "string" and name ~= "" and name or action
end

------------------------------------------------------------------------------
-- Import from OPie: your own rings, read from OPie's saved settings (as they were at your last
-- logout or reload) while OPie is loaded. Its built-in rings stay OPie's.
------------------------------------------------------------------------------

local function OPieStore()
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("OPie")
	local saved = _G.OPie_SavedData
	if not loaded or type(saved) ~= "table" or type(saved.PersistentStorage) ~= "table" then
		return nil
	end
	local store = saved.PersistentStorage.RingKeeper
	return type(store) == "table" and store or nil
end

function radial.CanImportOPie()
	return OPieStore() ~= nil
end

-- OPie writes spells in its macro text as {{spell:1/2}}: the first one you know (or the first).
local function OPieText(text)
	local unknown = false
	text = text:gsub("{{(%a+):([^}]*)}}", function(kind, ids)
		if kind ~= "spell" then
			unknown = true
			return ""
		end
		local first
		for id in ids:gmatch("%d+") do
			id = tonumber(id)
			first = first or id
			if IsPlayerSpell and IsPlayerSpell(id) then
				return SpellName(id) or ""
			end
		end
		return SpellName(first) or ""
	end)
	return not unknown and text or nil
end

-- An OPie slice as ours, or nil (OPie's own kinds: quest items, extra buttons...).
local function FromOPie(slice)
	local kind, value = slice[1], slice[2]
	if type(kind) ~= "string" then
		kind, value = type(slice.id) == "number" and "spell" or "imptext", slice.id
	end
	local ours
	if kind == "spell" and tonumber(value) then
		ours = { kind = "spell", id = tonumber(value), name = SpellName(tonumber(value)) }
	elseif kind == "item" and tonumber(value) then
		ours = { kind = "item", id = tonumber(value) }
	elseif kind == "toy" and tonumber(value) then
		ours = { kind = "toy", id = tonumber(value) }
	elseif kind == "mount" and tonumber(value) and type(C_MountJournal) == "table" then
		local _, spellID = C_MountJournal.GetMountInfoByID(tonumber(value))
		ours = spellID and { kind = "mount", id = spellID }
	elseif kind == "macro" and type(value) == "string" then
		ours = { kind = "macro", name = value }
	elseif kind == "raidmark" and tonumber(value) then
		ours = { kind = "marker", id = tonumber(value) }
	elseif (kind == "imptext" or kind == "macrotext") and type(value) == "string" then
		local text = OPieText(value)
		ours = text and text ~= "" and { kind = "macrotext", text = text }
	elseif kind == "ring" and type(value) == "string" then
		ours = { kind = "ring", opie = value } -- which of ours, once they're all in
	end
	if ours then
		if type(slice.show) == "string" and slice.show ~= "" then
			ours.showText = slice.show
		end
		if type(slice.caption) == "string" and slice.caption ~= "" then
			ours.label = slice.caption
		end
		if (type(slice.icon) == "string" or type(slice.icon) == "number") and slice.icon ~= "" then
			ours.icon = slice.icon
		end
	end
	return ours
end

-- Copies your OPie rings in (not ones already copied), with rings in rings and their slices'
-- show-when conditions. Returns a report: { rings = { names }, skipped = { "Ring: 2" (slices left
-- out) }, noKey = { names } (OPie's key wasn't a plain one, or is taken) }.
function radial.ImportOPie()
	local store = OPieStore()
	local report = { rings = {}, skipped = {}, noKey = {} }
	if not store then
		return report
	end
	local data = Data()
	data.importedOPie = data.importedOPie or {}
	local keys, added = {}, {}
	for key in pairs(store) do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in ipairs(keys) do
		local desc = store[key]
		local builtIn = type(desc) == "table" and type(desc._u) == "string" and desc._u:match("^OP")
		if type(desc) == "table" and not key:match("^OPie") and not builtIn and not data.importedOPie[key] then
			local ring = { id = data.nextID, name = type(desc.name) == "string" and desc.name or key, slices = {} }
			local skipped = 0
			for _, slice in ipairs(desc) do
				local ours = type(slice) == "table" and FromOPie(slice)
				if ours and #ring.slices < MAX_SLICES then
					table.insert(ring.slices, ours)
				else
					skipped = skipped + 1
				end
			end
			-- A plain key (OPie's "[group] ALT-Y" kind waits for you to set one).
			local hotkey = type(desc.hotkey) == "string" and desc.hotkey or nil
			if hotkey and not hotkey:find("[%[;]") and not radial.KeyOwner(hotkey) then
				ring.key = hotkey
			else
				table.insert(report.noKey, ring.name)
			end
			if type(desc.limit) == "string" then
				if desc.limit:match("^%u+$") then
					ring.limit = { class = desc.limit }
				elseif desc.limit:find("-", 1, true) then
					ring.limit = { character = (desc.limit:gsub("%-", " ", 1)) }
				end
			end
			if #ring.slices > 0 then
				data.nextID = data.nextID + 1
				data.importedOPie[key] = ring.id
				table.insert(data.rings, ring)
				table.insert(added, { ring = ring, skipped = skipped })
			end
		end
	end
	-- Rings in rings: the ring of ours each OPie ring became (now or before). One that wasn't
	-- copied (OPie's own) is left out.
	for _, each in ipairs(added) do
		local ring = each.ring
		for index = #ring.slices, 1, -1 do
			local slice = ring.slices[index]
			if slice.opie then
				local id = data.importedOPie[slice.opie]
				if type(id) == "number" and radial.Find(id) then
					slice.id, slice.opie = id, nil
				else
					DropSlice(ring, index)
					each.skipped = each.skipped + 1
				end
			end
		end
		table.insert(report.rings, ring.name)
		if each.skipped > 0 then
			table.insert(report.skipped, ("%s: %d"):format(ring.name, each.skipped))
		end
		ns:Debug("rings", "Imported OPie ring %s (%d slices, %d left out)", ring.name, #ring.slices, each.skipped)
	end
	Changed()
	return report
end

------------------------------------------------------------------------------

local HELP = {
	summary = "Radial Menus: your rings of spells, items and more",
	usage = {
		"/nra rings - open the ring editor",
	},
}

-- The tap and after-use settings were checkboxes (Keep a ring open after a tap / after using a
-- slice): now choices, as in the ring editor.
function module:Migrate(db)
	if db.radialMenusStayOpen ~= nil and db.radialMenusOnTap == nil then
		db.radialMenusOnTap = db.radialMenusStayOpen and "open" or "slice"
	end
	if db.radialMenusKeepAfterUse ~= nil and db.radialMenusAfterUse == nil then
		db.radialMenusAfterUse = db.radialMenusKeepAfterUse and "open" or "close"
	end
	db.radialMenusStayOpen, db.radialMenusKeepAfterUse = nil, nil
end

function module:OnInitialize()
	CreateSecureFrames()
	if radial.CreateDisplay then
		radial.CreateDisplay(anchor, catcher)
	end
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("SPELLS_CHANGED")
	events:RegisterEvent("BAG_UPDATE_DELAYED")
	events:RegisterEvent("QUEST_LOG_UPDATE")
	radial.FillAuto()
	Rebuild()
	ns:RegisterSlashCommand("rings", function()
		ns:OpenRings(true)
	end, HELP)
	ns:RegisterSlashCommand("ring", function()
		ns:OpenRings(true)
	end, HELP)
end

function module:OnEnabledChanged()
	Changed()
end

function module:OnOptionChanged()
	Changed()
end

ns:RegisterModule(module)
