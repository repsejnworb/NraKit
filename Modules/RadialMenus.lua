local _, ns = ...

-- Radial Menus: rings of spells, items, mounts, toys, macros, raid markers and NraKit's own
-- windows. Hold a ring's key, flick the mouse toward a slice and let go to use it; let go
-- without moving to use the ring's quick slice (or, with "Keep a ring open after a tap", the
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
	description = "Your own rings of spells, items, mounts, toys and macros: hold a ring's key, flick the mouse toward one and let go to use it. Works in combat. Comes with a Target Markers ring; /nra rings to make your own.",
	default = false,
	stage = "beta",
	debugName = "rings",
	options = {
		{
			key = "radialMenusOpenAt",
			header = "Using Rings",
			type = "choice",
			name = "Open rings",
			description = "Where a ring shows: at the mouse, or in the middle of the screen (you still flick from where the mouse is).",
			default = "mouse",
			choices = { { "mouse", "At the Mouse" }, { "center", "In the Middle of the Screen" } },
		},
		{
			key = "radialMenusStayOpen",
			name = "Keep a ring open after a tap",
			description = "Tap a ring's key without moving the mouse and the ring stays: click a slice to use it, or the middle for its quick slice. Right-click or Esc closes it. Off: a tap uses the quick slice.",
			default = false,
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
--          quick? (a slice's index), slices = { slice, ... } }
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

-- Skull at the top, then round in the game's order; the quick slice clears the marker.
local function TargetMarkers(id)
	local slices = {}
	for _, marker in ipairs({ 8, 7, 6, 5, 4, 3, 2, 1, 0 }) do
		table.insert(slices, { kind = "marker", id = marker })
	end
	return { id = id, name = "Target Markers", slices = slices, quick = #slices }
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

function radial.DeleteRing(id)
	local _, index = radial.Find(id)
	if index then
		table.remove(radial.Rings(), index)
		Changed()
	end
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
	table.remove(ring.slices, index)
	if ring.quick == index then
		ring.quick = nil
	elseif ring.quick and ring.quick > index then
		ring.quick = ring.quick - 1
	end
	Changed()
end

-- Moves a slice to another place round the ring; the quick slice stays the same slice.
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

function radial.SetQuick(ring, index)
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

function radial.DeadZone()
	return DEAD_ZONE * (ns:GetValue("radialMenusScale") or 100) / 100
end

------------------------------------------------------------------------------
-- The restricted code.
------------------------------------------------------------------------------

-- `index` from the mouse (0: the middle); needs ring, OX, OY.
local PICK = [[
	local index = 0
	local x, y = STAGE:GetMousePosition()
	if x and ring.n > 0 then
		local dx, dy = x * STAGE:GetWidth() - OX, y * STAGE:GetHeight() - OY
		if dx * dx + dy * dy >= DEAD * DEAD then
			local angle = (90 - math.deg(math.atan2(dy, dx))) % 360
			index = math.floor(angle * ring.n / 360 + 0.5) % ring.n + 1
		end
	end
]]

-- The slice's attributes onto the clicked button (self); none: nothing happens.
local APPLY = { "\tlocal slice = ring[index]\n" }
for _, name in ipairs(ATTRIBUTES) do
	table.insert(APPLY, ("\tself:SetAttribute(%q, slice and slice[%q])\n"):format(name, name))
end
table.insert(APPLY, "\tif not slice then\n\t\treturn false\n\tend\n")
APPLY = table.concat(APPLY)

local CLOSE_KEPT = [[
	if STAYING then
		STAYING = false
		CATCHER:Hide()
		CATCHER:ClearBindings()
		ANCHOR:Hide()
		local was = OPEN
		OPEN = nil
		if was == i then
			return false
		end
	end
]]

-- An opener (self) was clicked: its key went down or came up.
local OPENER = [[
	local i = self:GetAttribute("nrakit-ring")
	local ring = RINGS[i]
	if down then
]] .. CLOSE_KEPT .. [[
		if not ring then
			return false
		end
		local x, y = STAGE:GetMousePosition()
		if not x then
			return false
		end
		OX, OY, OPEN = x * STAGE:GetWidth(), y * STAGE:GetHeight(), i
		ANCHOR:SetAttribute("nrakit-ring", i)
		ANCHOR:SetAttribute("nrakit-x", OX)
		ANCHOR:SetAttribute("nrakit-y", OY)
		ANCHOR:ClearAllPoints()
		if CENTER then
			ANCHOR:SetPoint("CENTER", STAGE, "CENTER", 0, 0)
		else
			ANCHOR:SetPoint("CENTER", STAGE, "BOTTOMLEFT", OX, OY)
		end
		ANCHOR:Show()
		return false
	end
	if OPEN ~= i or not ring then
		return false
	end
]] .. PICK .. [[
	if index == 0 and STAY then
		STAYING = true
		CATCHER:Show()
		CATCHER:SetBindingClick(true, "ESCAPE", CATCHER, "RightButton")
		return false
	end
	OPEN = nil
	ANCHOR:Hide()
	if index == 0 then
		index = ring.quick or 0
	end
]] .. APPLY

-- A kept-open ring was clicked (self: the catcher): left uses, anything else closes.
local CATCHER_CLICK = [[
	local ring = STAYING and RINGS[OPEN]
	STAYING = false
	OPEN = nil
	self:Hide()
	self:ClearBindings()
	ANCHOR:Hide()
	if button ~= "LeftButton" or not ring then
		return false
	end
]] .. PICK .. [[
	if index == 0 then
		index = ring.quick or 0
	end
]] .. APPLY

local INIT = [[
	STAGE = self:GetFrameRef("stage")
	ANCHOR = self:GetFrameRef("anchor")
	CATCHER = self:GetFrameRef("catcher")
	RINGS = newtable()
	DEAD = 22
]]

local function Quote(value)
	if type(value) == "string" then
		return ("%q"):format(value)
	end
	return tostring(value)
end

-- The rings (`active`, in opener order) as restricted code to run on the header.
function radial.SetupSnippet(active)
	local lines = {
		"RINGS = newtable()",
		"STAYING, OPEN = false, nil",
		"DEAD = " .. Quote(radial.DeadZone()),
		"STAY = " .. Quote(ns:GetValue("radialMenusStayOpen") == true),
		"CENTER = " .. Quote(ns:GetValue("radialMenusOpenAt") == "center"),
		"local ring, slice",
	}
	for index, ring in ipairs(active) do
		table.insert(lines, ("ring = newtable() RINGS[%d] = ring ring.n = %d ring.quick = %s"):format(index,
			#ring.slices, ring.quick and ring.slices[ring.quick] and tostring(ring.quick) or "nil"))
		for sliceIndex, slice in ipairs(ring.slices) do
			local parts = { ("slice = newtable() ring[%d] = slice"):format(sliceIndex) }
			for name, value in pairs(radial.Attributes(slice) or {}) do
				table.insert(parts, ("slice[%q] = %s"):format(name, Quote(value)))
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
radial.active = {} -- the rings with an opener, in its order (what RINGS holds)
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
		opener:SetAttribute("nrakit-ring", index)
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
			if ring.key and #ring.slices > 0 and radial.ForMe(ring) then
				table.insert(active, ring)
			end
		end
	end
	radial.active = active
	for index, opener in ipairs(openers) do
		ClearOverrideBindings(opener)
		if not active[index] then
			opener:SetAttribute("type", nil)
		end
	end
	for index, ring in ipairs(active) do
		local opener = Opener(index)
		SetOverrideBindingClick(opener, false, ring.key, opener:GetName(), "LeftButton")
		ns:Debug("rings", "Ring %d %s on %s, %d slices", index, ring.name, ring.key, #ring.slices)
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

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if pending then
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

-- "ALT-Q" as the game writes it in Key Bindings ("Alt-Q", "Mouse Button 4").
function radial.KeyText(key)
	if not key then
		return "No Key"
	end
	if GetBindingText then
		local text = GetBindingText(key)
		if type(text) == "string" and text ~= "" then
			return text
		end
	end
	return key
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

-- An OPie slice as ours, or nil (a kind we don't have yet: a ring in a ring, OPie's own).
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
	end
	if ours then
		if type(slice.caption) == "string" and slice.caption ~= "" then
			ours.label = slice.caption
		end
		if (type(slice.icon) == "string" or type(slice.icon) == "number") and slice.icon ~= "" then
			ours.icon = slice.icon
		end
	end
	return ours
end

-- Copies your OPie rings in (not ones already copied). Returns a report:
-- { rings = { names }, skipped = { "Ring: 2" (slices left out) }, conditions = n (slices that lost
-- OPie's show-when condition), noKey = { names } (OPie's key wasn't a plain one, or is taken) }.
function radial.ImportOPie()
	local store = OPieStore()
	local report = { rings = {}, skipped = {}, conditions = 0, noKey = {} }
	if not store then
		return report
	end
	local data = Data()
	data.importedOPie = data.importedOPie or {}
	local keys = {}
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
					if slice.show then
						report.conditions = report.conditions + 1
					end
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
				data.importedOPie[key] = true
				table.insert(data.rings, ring)
				table.insert(report.rings, ring.name)
				if skipped > 0 then
					table.insert(report.skipped, ("%s: %d"):format(ring.name, skipped))
				end
				ns:Debug("rings", "Imported OPie ring %s (%d slices, %d skipped)", ring.name, #ring.slices, skipped)
			end
		end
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

function module:OnInitialize()
	CreateSecureFrames()
	if radial.CreateDisplay then
		radial.CreateDisplay(anchor, catcher)
	end
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("SPELLS_CHANGED")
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
