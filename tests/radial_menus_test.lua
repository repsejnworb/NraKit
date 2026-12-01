-- Radial Menus: the rings, the restricted code that opens them and uses a slice (run here in a
-- stand-in for the game's restricted environment), the editor and the OPie import.

local bindings = {} -- key -> button name
SetOverrideBindingClick = function(owner, _, key, buttonName)
	bindings[key] = buttonName
	owner.boundKeys = owner.boundKeys or {}
	owner.boundKeys[key] = true
end
ClearOverrideBindings = function(owner)
	for key in pairs(owner.boundKeys or {}) do
		bindings[key] = nil
	end
	owner.boundKeys = {}
end
UnitClass = function()
	return "Mage", "MAGE"
end
local modifiers = { alt = false }
IsAltKeyDown = function()
	return modifiers.alt
end
IsControlKeyDown = function()
	return false
end
IsShiftKeyDown = function()
	return false
end
local cursor -- what GetCursorInfo gives
GetCursorInfo = function()
	if cursor then
		return unpack(cursor)
	end
end
ClearCursor = function()
	cursor = nil
end

local SPELLS = {
	{ name = "Frostbolt", spellID = 116, iconID = 135846 },
	{ name = "Blink", spellID = 1953, iconID = 135736 },
	{ name = "Frost Nova", spellID = 122, iconID = 135848 },
}

return {
	enable = { "radialMenus" },
	run = function(t, ns, wow)
		local radial = ns.radial
		C_SpellBook = {
			GetNumSpellBookSkillLines = function()
				return 1
			end,
			GetSpellBookSkillLineInfo = function()
				return { itemIndexOffset = 0, numSpellBookItems = #SPELLS }
			end,
			GetSpellBookItemInfo = function(index)
				local spell = SPELLS[index]
				return spell and { name = spell.name, spellID = spell.spellID, iconID = spell.iconID, isPassive = false }
			end,
		}
		C_Spell.GetSpellName = function(id)
			for _, spell in ipairs(SPELLS) do
				if spell.spellID == id then
					return spell.name
				end
			end
		end

		-- The game's restricted environment, small: one per header, frames as their own handles.
		local stage, anchor, catcher = NraKitRingStage, NraKitRingAnchor, NraKitRingCatcher
		stage:SetSize(1000, 800)
		local mouse = { x = 500, y = 400 }
		rawset(stage, "GetMousePosition", function()
			return mouse.x / 1000, mouse.y / 800
		end)
		for _, frame in ipairs({ NraKitRingHeader, stage, anchor, catcher }) do
			rawset(frame, "GetFrameRef", function(self, label)
				return wow.secure.refs[self][label]
			end)
			-- Bindings the restricted code sets: key -> the button name it clicks with.
			rawset(frame, "bound", {})
			rawset(frame, "SetBindingClick", function(self, _, key, _, mouseButton)
				self.bound[key] = mouseButton or "LeftButton"
			end)
			rawset(frame, "ClearBindings", function(self)
				rawset(self, "bound", {})
			end)
		end
		-- Macro conditionals: what's true now ("[combat]" -> "" when in combat, else nil).
		local now = {}
		SecureCmdOptionParse = function(condition)
			for clause in condition:gmatch("%[([^%]]*)%]") do
				local all = true
				for part in clause:gmatch("[^,]+") do
					all = all and now[part] == true
				end
				if all then
					return ""
				end
			end
		end
		local env = { newtable = function()
			return {}
		end, math = math, tostring = tostring, tonumber = tonumber, strmatch = string.match,
		SecureCmdOptionParse = function(condition)
			return SecureCmdOptionParse(condition)
		end }
		local function Run(body, self, ...)
			local chunk = assert(loadstring("local self, button, down = ...\n" .. body))
			setfenv(chunk, env)
			return chunk(self, ...)
		end
		local done = 0 -- header snippets already run
		local function Sync()
			for index = done + 1, #wow.secure.executed do
				local each = wow.secure.executed[index]
				Run(each.body, each.frame)
			end
			done = #wow.secure.executed
		end
		-- A ring's key: down, the mouse moves by (dx, dy), up. Returns the button's attributes
		-- when it does something (nil: nothing).
		local function UseRing(key, dx, dy)
			Sync()
			local opener = _G[bindings[key]]
			mouse.x, mouse.y = 500, 400
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", true)
			mouse.x, mouse.y = 500 + (dx or 0), 400 + (dy or 0)
			if Run(wow.secure.wraps[opener].body, opener, "LeftButton", false) == false then
				return nil
			end
			return rawget(opener, "attributes")
		end
		local function Click(dx, dy, mouseButton)
			mouse.x, mouse.y = 500 + (dx or 0), 400 + (dy or 0)
			if Run(wow.secure.wraps[catcher].body, catcher, mouseButton or "LeftButton") == false then
				return nil
			end
			return rawget(catcher, "attributes")
		end

		t.test("starts with a Target Markers ring: skull on top, Clear Marker the tap slice, no key yet", function()
			local ring = radial.Rings()[1]
			t.equal(ring.name, "Target Markers", "the ring")
			t.equal(#ring.slices, 9, "8 markers and Clear")
			t.equal(ring.slices[1].id, 8, "skull first, at the top")
			t.equal(ring.quick, 9, "Clear Marker is the tap slice")
			t.equal(radial.Describe(ring.slices[9]), "Clear Marker", "named")
			t.equal(ring.key, nil, "no key: nothing taken from your bindings")
			t.equal(next(bindings), nil, "so no key in use")
		end)

		t.test("and a Trade Skills ring: only the professions this character knows show", function()
			local trades = radial.Rings()[2]
			t.equal(trades.name, "Trade Skills", "second")
			t.equal(trades.key, nil, "no key yet")
			local names = { [3273] = "First Aid", [2259] = "Alchemy", [3101] = "Alchemy", [2018] = "Blacksmithing" }
			local getName = C_Spell.GetSpellName
			C_Spell.GetSpellName = function(id)
				return names[id] or getName(id)
			end
			IsPlayerSpell = function(id)
				return id == 3273
			end
			-- Journeyman Alchemy in the spellbook: the ring's Apprentice id still counts (by name).
			table.insert(SPELLS, { name = "Alchemy", spellID = 3101, iconID = 1 })
			t.ok(radial.Knows(trades.slices[1]), "First Aid, known")
			t.ok(radial.Knows(trades.slices[4]), "Alchemy, another rank")
			t.ok(not radial.Knows(trades.slices[5]), "Blacksmithing, not known")
			-- Professions are in the professions book, not the spellbook's tabs.
			local getInfo = C_SpellBook.GetSpellBookItemInfo
			C_SpellBook.GetSpellBookItemInfo = function(index)
				if index == 51 then
					return { name = "Blacksmithing", spellID = 3538, iconID = 1, isPassive = false }
				end
				return getInfo(index)
			end
			GetProfessions = function()
				return 7, nil, nil, nil, nil
			end
			GetProfessionInfo = function(index)
				if index == 7 then
					return "Blacksmithing", 1, 150, 225, 1, 50
				end
			end
			t.ok(radial.Knows(trades.slices[5]), "Expert Blacksmithing, from the professions book")
			local suggested = false
			for _, spell in ipairs(radial.SpellbookSpells()) do
				suggested = suggested or spell.name == "Blacksmithing"
			end
			t.ok(suggested, "and suggested as a spell")
			GetProfessions, GetProfessionInfo, C_SpellBook.GetSpellBookItemInfo = nil, nil, getInfo
			radial.SetKey(trades, "T")
			Sync()
			UseRing("T", 0, 0)
			t.equal(anchor:GetAttribute("nrakit-visible"), "1,4,", "the live ring shows First Aid and Alchemy")
			t.equal(UseRing("T", 0, -100).spell, "Alchemy", "two slices: Alchemy below")
			radial.SetKey(trades, nil)
			table.remove(SPELLS)
			IsPlayerSpell = nil
			C_Spell.GetSpellName = getName
			-- Players who had rings before it came: added once, after Target Markers.
			local data = NraKitDB.radialMenusData
			table.remove(data.rings, 2)
			data.seededTrades = nil
			t.equal(radial.Rings()[2].name, "Trade Skills", "added")
			t.equal(radial.Rings()[3].name, "Quest Items", "then Quest Items")
			t.equal(radial.Rings()[4], nil, "once")
			-- One made before Find Minerals and Find Herbs: they're added after Smelting, once.
			local old = radial.Rings()[2]
			table.remove(old.slices, 12)
			table.remove(old.slices, 12)
			data.seededFind = nil
			radial.Rings()
			t.equal(old.slices[12].id, 2580, "Find Minerals after Smelting")
			t.equal(old.slices[13].id, 2383, "then Find Herbs")
			t.equal(#old.slices, 16, "all of them")
		end)

		t.test("the slice under the mouse: the first at the top, then clockwise", function()
			t.equal(radial.Pick(0, 5, 4, 10), 0, "near the middle: none")
			t.equal(radial.Pick(0, 50, 4, 10), 1, "up")
			t.equal(radial.Pick(50, 0, 4, 10), 2, "right")
			t.equal(radial.Pick(0, -50, 4, 10), 3, "down")
			t.equal(radial.Pick(-50, 0, 4, 10), 4, "left")
			t.equal(radial.Pick(-10, 50, 4, 10), 1, "a bit left of up is still up")
		end)

		local markers = radial.Rings()[1]
		t.test("with a key, its key opens it: flick and let go to use a slice", function()
			radial.SetKey(markers, "ALT-R")
			t.equal(bindings["ALT-R"], "NraKitRing1", "Alt-R clicks the ring's button")
			local used = UseRing("ALT-R", 0, 100)
			t.equal(used and used.type, "raidtarget", "a marker")
			t.equal(used.marker, 8, "up: the skull")
			t.equal(used.action, "toggle", "on, or off again")
			used = UseRing("ALT-R", 100, 0)
			t.equal(used.marker, 6, "right: the third slice, the square")
			t.ok(not anchor:IsShown(), "the ring closes")
		end)

		t.test("let go without moving: the tap slice", function()
			local used = UseRing("ALT-R", 3, -4)
			t.equal(used and used.action, "clear", "Clear Marker")
			t.equal(used.marker, nil, "no marker left over from before")
			radial.SetTapSlice(markers, nil)
			t.equal(UseRing("ALT-R", 0, 0), nil, "no tap slice: nothing")
			radial.SetTapSlice(markers, 9)
		end)

		t.test("the ring shows where the mouse is while the key is down", function()
			Sync()
			local opener = _G[bindings["ALT-R"]]
			mouse.x, mouse.y = 300, 200
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", true)
			t.ok(anchor:IsShown(), "shown")
			t.equal(anchor:GetAttribute("nrakit-x"), 300, "at the mouse")
			t.equal(anchor:GetAttribute("nrakit-y"), 200, "at the mouse")
			t.equal(radial.display.ring, markers, "the live ring draws this ring")
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", false)
			t.ok(not anchor:IsShown(), "gone")
		end)

		t.test("Keep a ring open after a tap: click a slice, the middle, or right-click to close", function()
			ns:SetSetting("radialMenusOnTap", "open")
			t.equal(UseRing("ALT-R", 0, 0), nil, "a tap uses nothing")
			t.ok(catcher:IsShown() and anchor:IsShown(), "the ring stays, waiting for a click")
			t.equal(catcher.bound.ESCAPE, "RightButton", "Esc closes it")
			local used = Click(0, 100)
			t.equal(used and used.marker, 8, "clicked the skull")
			t.ok(not catcher:IsShown() and not anchor:IsShown(), "closed")
			UseRing("ALT-R", 0, 0)
			used = Click(0, 0)
			t.equal(used and used.action, "clear", "the middle: the tap slice")
			UseRing("ALT-R", 0, 0)
			t.equal(Click(0, 100, "RightButton"), nil, "right-click: nothing")
			t.ok(not anchor:IsShown(), "and closed")
			UseRing("ALT-R", 0, 0)
			t.equal(UseRing("ALT-R", 0, 100), nil, "its key again closes it")
			t.ok(not anchor:IsShown(), "closed")
			ns:SetSetting("radialMenusOnTap", "slice")
			t.equal(UseRing("ALT-R", 0, 100).marker, 8, "off again: flick works as before")
		end)

		t.test("a ring's own settings win over the feature's: keep open, size", function()
			radial.SetRingOption(markers, "stayOpen", true)
			t.equal(UseRing("ALT-R", 0, 0), nil, "this ring stays open after a tap, though the setting is off")
			t.ok(catcher:IsShown(), "waiting for a click")
			Click(0, 0, "RightButton")
			t.equal(UseRing("ALT-R", 0, 25).marker, 8, "a short flick picks a slice at 100%")
			radial.SetRingOption(markers, "scale", 150)
			t.equal(radial.DeadZone(markers), 33, "bigger: the middle is bigger too")
			t.equal(UseRing("ALT-R", 0, 25), nil, "the same flick is the middle now (kept open)")
			Click(0, 0, "RightButton")
			radial.SetRingOption(markers, "stayOpen", false)
			t.equal(UseRing("ALT-R", 0, 25).action, "clear", "kept-open off for this ring, though the setting is on")
			radial.SetRingOption(markers, "scale", nil)
			radial.SetRingOption(markers, "stayOpen", nil)
			ns:SetSetting("radialMenusOnTap", "open")
			t.ok(radial.StaysOpen(markers), "no setting of its own: the feature's")
			ns:SetSetting("radialMenusOnTap", "slice")
			radial.SetRingOption(markers, "openAt", "center")
			t.ok(wow.secure.executed[#wow.secure.executed].body:find("ring.center = true", 1, true), "opens in the middle")
			radial.SetRingOption(markers, "openAt", nil)
		end)

		t.test("keep a ring open after using a slice: mark one, then the next", function()
			radial.SetRingOption(markers, "keepOpen", true)
			local used = UseRing("ALT-R", 0, 100)
			t.equal(used and used.marker, 8, "the skull")
			t.ok(anchor:IsShown() and catcher:IsShown(), "the ring stays, waiting for a click")
			used = Click(100, 0)
			t.equal(used and used.marker, 6, "then the square")
			t.ok(anchor:IsShown(), "still open")
			t.equal(Click(0, 0, "RightButton"), nil, "right-click closes it")
			t.ok(not anchor:IsShown() and not catcher:IsShown(), "closed")
			radial.SetRingOption(markers, "keepOpen", nil)
			UseRing("ALT-R", 0, 100)
			t.ok(not anchor:IsShown(), "back to the setting (off): closes after use")
		end)

		t.test("number keys use slices while a ring is open (held or waiting)", function()
			Sync()
			local opener = _G[bindings["ALT-R"]]
			mouse.x, mouse.y = 500, 400
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", true)
			t.equal(anchor.bound["1"], "Slice1", "1 is bound while it's open")
			t.equal(anchor.bound["9"], "Slice9", "and 9")
			t.equal(anchor.bound["0"], nil, "0 only with ten slices")
			local used = Run(wow.secure.wraps[catcher].body, catcher, "Slice2") and rawget(catcher, "attributes")
			t.equal(used and used.marker, 7, "2: the second slice, the cross")
			t.ok(not anchor:IsShown(), "used: closed")
			t.equal(next(anchor.bound), nil, "the number keys are yours again")
			t.equal(Run(wow.secure.wraps[opener].body, opener, "LeftButton", false), false, "letting go of the key after: nothing more")
			ns:SetSetting("radialMenusNumberKeys", false)
			Sync()
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", true)
			t.equal(anchor.bound["1"], nil, "turned off: 1 stays your action bar's")
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", false)
			ns:SetSetting("radialMenusNumberKeys", true)
			radial.SetRingOption(markers, "numberKeys", false)
			Sync()
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", true)
			t.equal(anchor.bound["1"], nil, "off for this ring only")
			t.equal(radial.display.slices[1].number.text, "", "and no numbers on its slices")
			Run(wow.secure.wraps[opener].body, opener, "LeftButton", false)
			radial.SetRingOption(markers, "numberKeys", nil)
		end)

		t.test("red out of range, blue short of mana, as action bars", function()
			local exists = UnitExists
			UnitExists = function(unit)
				return unit == "target" or exists(unit)
			end
			C_Spell.IsSpellInRange = function()
				return false
			end
			t.equal(radial.Reach({ kind = "spell", id = 116 }), "range", "out of range")
			C_Spell.IsSpellUsable = function()
				return false, true
			end
			t.equal(radial.Reach({ kind = "spell", id = 116 }), "power", "short of mana first")
			C_Spell.IsSpellInRange, C_Spell.IsSpellUsable, UnitExists = nil, nil, exists
			t.equal(radial.Reach({ kind = "spell", id = 116 }), nil, "fine")
		end)

		t.test("spells cast by name (your highest rank), mounts and toys by id, items by item:id", function()
			t.equal(radial.Attributes({ kind = "spell", id = 116 }).spell, "Frostbolt", "spell")
			t.equal(radial.Attributes({ kind = "item", id = 6948 }).item, "item:6948", "item")
			t.equal(radial.Attributes({ kind = "toy", id = 1234 }).toy, 1234, "toy")
			local macro = radial.Attributes({ kind = "macrotext", text = "/cast Blink" })
			t.equal(macro.type, "macro", "macro text")
			t.equal(macro.macrotext, "/cast Blink", "macro text")
		end)

		t.test("changes in combat wait for it to end", function()
			local before = #wow.secure.executed
			wow.data.inCombat = true
			local ring = radial.NewRing("Combat")
			radial.AddSlice(ring, { kind = "spell", id = 116 })
			radial.SetKey(ring, "F")
			t.equal(#wow.secure.executed, before, "nothing changed in combat")
			t.ok(radial.IsPending(), "waiting")
			t.equal(bindings["F"], nil, "no key yet")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			t.ok(#wow.secure.executed > before, "set up after combat")
			t.equal(bindings["F"], "NraKitRing2", "its key works")
			t.equal(UseRing("F", 0, 100).spell, "Frostbolt", "and casts")
			radial.DeleteRing(ring.id)
			t.equal(bindings["F"], nil, "deleted: its key is free again")
		end)

		t.test("a ring for another class or character isn't set up here", function()
			local ring = radial.NewRing("Warrior Stuff")
			radial.AddSlice(ring, { kind = "spell", id = 116 })
			radial.SetKey(ring, "G")
			t.equal(bindings["G"], "NraKitRing2", "everyone: here too")
			radial.SetLimit(ring, { class = "WARRIOR" })
			t.equal(bindings["G"], nil, "warriors only: not on a mage")
			radial.SetLimit(ring, { character = ns:PlayerName() })
			t.equal(bindings["G"], "NraKitRing2", "only this character: here")
			radial.DeleteRing(ring.id)
		end)

		t.test("NraKit's own windows on a slice", function()
			local opened = false
			local tab
			for _, each in ipairs(ns.UI.GetTabs(false)) do
				if each.key == "rings" then
					tab = each
				end
			end
			local realOpen = tab.open
			tab.open = function()
				opened = true
			end
			local slice = { kind = "nrakit", id = "tab:rings" }
			t.equal(radial.Describe(slice), "Radial Menus", "named after the window")
			local ring = radial.NewRing("NraKit")
			radial.AddSlice(ring, slice)
			radial.SetKey(ring, "H")
			local used = UseRing("H", 0, 100)
			t.equal(used.type, "nrakit", "the button's own action")
			local opener = _G[bindings["H"]]
			opener.nrakit(opener)
			t.ok(opened, "opens the window")
			tab.open = realOpen
			radial.DeleteRing(ring.id)
		end)

		t.test("a ring inside a ring: let go on it and that ring opens in its place, to click", function()
			local inner = radial.NewRing("Portals")
			radial.AddSlice(inner, { kind = "spell", id = 1953 })
			radial.AddSlice(inner, { kind = "spell", id = 122 })
			local outer = radial.NewRing("Travel")
			radial.AddSlice(outer, { kind = "ring", id = inner.id })
			radial.AddSlice(outer, { kind = "spell", id = 116 })
			radial.SetKey(outer, "J")
			t.equal(radial.Describe(outer.slices[1]), "Portals", "named after the ring")
			t.equal(UseRing("J", 0, 100), nil, "letting go on it uses nothing")
			t.ok(anchor:IsShown() and catcher:IsShown(), "the ring stays open, to click")
			t.equal(radial.active[anchor:GetAttribute("nrakit-ring")], inner, "now showing Portals")
			t.equal(radial.display.ring, inner, "and so does the look")
			t.equal(UseRing("J", 0, 100), nil, "Travel's key again closes it")
			t.ok(not anchor:IsShown() and not catcher:IsShown(), "closed")
			UseRing("J", 0, 100)
			local used = Click(100, 0)
			t.equal(used and used.spell, "Frost Nova", "its second slice, to the right")
			t.ok(not anchor:IsShown(), "closed")
			t.equal(UseRing("J", 0, -100).spell, "Frostbolt", "the outer ring's own slices still work")
			radial.DeleteRing(inner.id)
			t.equal(#outer.slices, 1, "deleting Portals takes its slice out of Travel")
			t.equal(outer.slices[1].id, 116, "Frostbolt left")
			radial.DeleteRing(outer.id)
		end)

		t.test("Show Only: a slice shows only when its conditions fit, checked as the ring opens", function()
			local ring = radial.NewRing("Fight")
			radial.AddSlice(ring, { kind = "spell", id = 116, show = { combat = "combat" } })
			radial.AddSlice(ring, { kind = "spell", id = 1953 })
			radial.AddSlice(ring, { kind = "spell", id = 122, show = { combat = "nocombat", group = "nogroup" } })
			radial.SetTapSlice(ring, 1)
			radial.SetKey(ring, "K")
			t.equal(radial.ConditionText(ring.slices[3]), "[nocombat,nogroup]", "as a macro conditional")
			t.equal(radial.ConditionWords(ring.slices[3]), "out of combat, solo", "in words")
			now = { nocombat = true, nogroup = true }
			t.equal(UseRing("K", 0, 100).spell, "Blink", "out of combat: Blink and Frost Nova, Blink on top")
			t.equal(UseRing("K", 0, -100).spell, "Frost Nova", "Frost Nova below")
			t.equal(anchor:GetAttribute("nrakit-visible"), "2,3,", "the look is told which show")
			t.equal(#radial.display.order, 2, "and draws two")
			t.equal(UseRing("K", 0, 0), nil, "the tap slice (Frostbolt) doesn't show: nothing")
			now = { combat = true, nogroup = true }
			t.equal(UseRing("K", 0, 100).spell, "Frostbolt", "in combat: Frostbolt on top")
			t.equal(UseRing("K", 0, 0).spell, "Frostbolt", "and it's the tap slice")
			ring.slices[2].showText = "[group]"
			radial.Changed()
			t.equal(UseRing("K", 0, -100).spell, "Frostbolt", "an OPie condition counts too: only Frostbolt, every way")
			t.equal(anchor:GetAttribute("nrakit-visible"), "1,", "alone")
			radial.DeleteRing(ring.id)
			now = {}
		end)

		t.test("Quest Items fills itself from your bags and quest log, as you loot and hand in", function()
			local ring
			for _, each in ipairs(radial.Rings()) do
				if each.auto == "questItems" then
					ring = each
				end
			end
			t.ok(ring, "the Quest Items ring")
			local bag = {} -- slot -> { itemID, quest }
			C_Container.GetContainerNumSlots = function(index)
				return index == 0 and 4 or 0
			end
			C_Container.GetContainerItemInfo = function(index, slot)
				return index == 0 and bag[slot] and { itemID = bag[slot].itemID } or nil
			end
			C_Container.GetContainerItemQuestInfo = function(index, slot)
				return index == 0 and bag[slot] and bag[slot].quest or { isQuestItem = false }
			end
			C_Item.GetItemSpell = function(itemID)
				return itemID == 5000 and "Use" or nil
			end
			bag[1] = { itemID = 5000, quest = { isQuestItem = true } } -- usable quest item
			bag[2] = { itemID = 5001, quest = { isQuestItem = true } } -- quest item, nothing to use
			bag[3] = { itemID = 5002, quest = { questID = 99, isActive = false } } -- starts a quest
			bag[4] = { itemID = 2589, quest = { isQuestItem = false } } -- linen cloth
			GetQuestLogSpecialItemInfo = function(index)
				return index == 1 and "|Hitem:5003::|h" or nil
			end
			C_QuestLog.GetNumQuestLogEntries = function()
				return 1
			end
			wow.fire("BAG_UPDATE_DELAYED")
			t.equal(#ring.slices, 3, "the usable one, the quest starter and the quest log's")
			t.equal(ring.slices[1].id, 5000, "usable")
			t.equal(ring.slices[2].id, 5002, "starts a quest")
			t.equal(ring.slices[3].id, 5003, "from the quest log")
			radial.SetKey(ring, "Q")
			t.equal(UseRing("Q", 0, 100).item, "item:5000", "uses it")
			wow.data.inCombat = true
			bag[1] = nil
			wow.fire("BAG_UPDATE_DELAYED")
			t.equal(#ring.slices, 3, "in combat: as it was")
			wow.data.inCombat = false
			wow.fire("PLAYER_REGEN_ENABLED")
			t.equal(#ring.slices, 2, "after combat: the used one's gone")
			bag = {}
			GetQuestLogSpecialItemInfo = nil
			wow.fire("QUEST_LOG_UPDATE")
			t.equal(#ring.slices, 0, "all handed in: empty")
			t.equal(UseRing("Q", 0, 100), nil, "still opens (and says there's nothing), uses nothing")
			t.ok(not anchor:IsShown(), "closed")
			radial.SetKey(ring, nil)
		end)

		t.test("turned off: no ring keys", function()
			ns:SetSetting("radialMenus", false)
			t.equal(bindings["ALT-R"], nil, "Alt-R is yours again")
			ns:SetSetting("radialMenus", true)
			t.equal(bindings["ALT-R"], "NraKitRing1", "back on")
		end)

		------------------------------------------------------------------------
		-- The editor
		------------------------------------------------------------------------

		local function Search()
			return radial.searchBox
		end
		local function Suggested()
			local items = {}
			for _, frame in ipairs(wow.frames) do
				local item = rawget(frame, "item")
				if type(item) == "table" and wow.visible(frame) then
					items[item.text] = item.note
				end
			end
			return items
		end
		local function Selected()
			for _, ring in ipairs(radial.Rings()) do
				if ring.name == "New Ring" then
					return ring
				end
			end
		end
		local function Shown(text)
			return wow.findAll(function(frame)
				local value = rawget(frame, "text")
				if type(value) == "table" then
					value = rawget(value, "text")
				end
				return type(value) == "string" and value:find(text, 1, true) and wow.visible(frame)
			end)[1]
		end

		t.test("New Ring, then one search for every kind: spells, markers, NraKit's windows...", function()
			ns:OpenRings(true)
			t.ok(NraKitRingsFrame:IsShown(), "the editor opens")
			-- Esc closes it: nothing in it takes the keyboard (until you set a key).
			local taking = wow.findAll(function(frame)
				return frame.kind ~= "EditBox" and rawget(frame, "keyboard") == true and wow.visible(frame)
			end)
			t.equal(#taking, 0, "no frame takes the keys, Esc included")
			t.ok(wow.click("New Ring"), "New Ring")
			local ring = Selected()
			t.ok(ring, "made")
			local box = Search()
			t.ok(box, "the search box under the ring")
			box:SetFocus()
			wow.type(box, "fro")
			local items = Suggested()
			t.equal(items["Frostbolt"], "spell", "your spells, saying what they are")
			t.ok(items["Frost Nova"], "both")
			wow.type(box, "sku")
			t.equal(Suggested()["Skull"], "raid marker", "raid markers too")
			wow.type(box, "radial")
			t.equal(Suggested()["Radial Menus"], "NraKit window", "and NraKit's windows")
			wow.type(box, "Frostbolt")
			t.ok(wow.click("Add"), "Add")
			t.equal(#ring.slices, 1, "added")
			t.equal(ring.slices[1].id, 116, "Frostbolt")
			wow.type(box, "skull")
			box.scripts.OnEnterPressed(box)
			t.equal(ring.slices[2].kind, "marker", "Enter adds too, any kind")
			wow.type(box, "Not A Thing")
			wow.click("Add")
			t.equal(#ring.slices, 2, "a name that's nothing isn't added")
			t.ok(Shown("Nothing called Not A Thing"), "and it says so")
			radial.RemoveSlice(ring, 2)
		end)

		t.test("More...: markers, rings, NraKit's windows and Macro Text", function()
			local ring = Selected()
			local root = wow.newMenu()
			radial.MoreMenu(root, ring)
			local markers = wow.menuEntry(root.entries, "Raid Marker")
			t.ok(markers and wow.menuEntry(markers.entries, "Skull"), "raid markers")
			local rings = wow.menuEntry(root.entries, "Ring (opens it)")
			t.ok(rings and wow.menuEntry(rings.entries, "Target Markers"), "your other rings")
			t.equal(wow.menuEntry(rings.entries, "New Ring"), nil, "not this one")
			wow.menuEntry(root.entries, "Macro Text...").onClick()
			local box = Search()
			t.equal(rawget(box.hint, "text"), "/cast [mod:shift] Blink; Frost Nova", "the box takes a macro now")
			wow.type(box, "/cast Blink")
			wow.click("Add")
			t.equal(ring.slices[#ring.slices].text, "/cast Blink", "added")
			t.equal(rawget(Search().hint, "text"), "Add a spell, item, mount, toy or macro...", "back to searching")
			radial.RemoveSlice(ring, #ring.slices)
		end)

		t.test("drop things on the ring to add them", function()
			local ring = Selected()
			cursor = { "spell", 2, "spell", 1953 }
			t.equal(radial.FromCursor().id, 1953, "a spell from the spellbook")
			cursor = { "item", 6948 }
			t.equal(radial.FromCursor().kind, "item", "an item from the bags")
			cursor = { "spell", 2, "spell", 1953 }
			-- The ring takes the drop.
			for _, frame in ipairs(wow.frames) do
				if frame.scripts.OnReceiveDrag and wow.visible(frame) then
					frame.scripts.OnReceiveDrag(frame)
					break
				end
			end
			t.equal(#ring.slices, 2, "dropped")
			t.equal(ring.slices[2].id, 1953, "Blink")
			t.equal(cursor, nil, "the cursor is empty again")
		end)

		t.test("a slice picked: the inspector shows it; change it, name it, make it the tap slice", function()
			local ring = Selected()
			local slice = radial.display -- (the live ring isn't the editor's)
			local editorSlice
			for _, frame in ipairs(wow.frames) do
				if rawget(frame, "place") == 2 and frame.scripts.OnClick and wow.visible(frame) then
					editorSlice = frame
				end
			end
			t.ok(editorSlice, "the editor's second slice")
			editorSlice.scripts.OnClick(editorSlice, "LeftButton")
			t.ok(Shown("SLICE"), "the slice's panel")
			t.ok(Shown("Blink"), "its name")
			t.ok(wow.click("Tap Slice"), "Tap Slice")
			t.equal(ring.quick, 2, "it's the tap slice")
			t.ok(wow.click("Change..."), "Change...")
			local box = Search()
			t.ok(rawget(box.hint, "text"):find("Change Blink to", 1, true), "the box says what it changes")
			wow.type(box, "Frost Nova")
			wow.click("Change")
			t.equal(ring.slices[2].id, 122, "changed")
			t.equal(#ring.slices, 2, "not added")
			t.equal(ring.quick, 2, "still the tap slice")
			t.ok(wow.click("Done"), "Done")
			t.ok(Shown("RING"), "back to the ring's panel")
			_ = slice
		end)

		t.test("move and remove keep the tap slice right", function()
			local ring = Selected()
			radial.MoveSlice(ring, 2, 1)
			t.equal(ring.slices[1].id, 122, "moved")
			t.equal(ring.quick, 1, "the tap slice moved with it")
			radial.RemoveSlice(ring, 1)
			t.equal(ring.quick, nil, "removed: no tap slice")
			t.equal(#ring.slices, 1, "one left")
		end)

		t.test("a key: press it (with Alt); another ring's key is refused; it reads like a keycap", function()
			local ring = Selected()
			modifiers.alt = true
			radial.TakeKey("R")
			t.equal(ring.key, nil, "Alt-R is Target Markers' already")
			radial.TakeKey("Q")
			modifiers.alt = false
			t.equal(ring.key, "ALT-Q", "Alt-Q")
			t.equal(bindings["ALT-Q"] ~= nil, true, "in use at once")
			t.equal(radial.KeyText("ALT-SHIFT-q"), "Alt + Shift + Q", "keycap")
			t.equal(radial.KeyText("BUTTON4"), "Mouse 4", "a mouse button")
			t.ok(Shown("Alt + Q"), "on the keycap")
		end)

		t.test("the ring's panel: its own settings, Default naming Radial Menus'", function()
			local ring = Selected()
			t.ok(Shown("Default (Use the Tap Slice)"), "On Tap")
			t.ok(Shown("Default (Close the Ring)"), "After Use")
			t.ok(Shown("Default (On)"), "Number Keys")
			radial.SetRingOption(ring, "numberKeys", false)
			local off = Shown("Off")
			t.ok(off, "its own shows")
			t.ok(wow.click("Reset to Defaults"), "Reset to Defaults")
			t.equal(ring.numberKeys, nil, "back to Settings")
			ns:SetSetting("radialMenusOnTap", "open")
			t.ok(Shown("Default (Keep the Ring Open)"), "Default follows Settings")
			ns:SetSetting("radialMenusOnTap", "slice")
		end)

		t.test("...: Duplicate, Share in Chat, Delete (asked first)", function()
			local ring = Selected()
			local root = wow.newMenu()
			radial.RingMenu(root, ring)
			local count = #radial.Rings()
			wow.menuEntry(root.entries, "Duplicate").onClick()
			t.equal(#radial.Rings(), count + 1, "a copy")
			local copy = radial.Rings()[#radial.Rings()]
			t.equal(copy.name, "New Ring Copy", "named so")
			t.equal(copy.key, nil, "without the key")
			radial.DeleteRing(copy.id)
			-- Picked again: the copy went.
			ns:OpenRings(true)
			root = wow.newMenu()
			radial.RingMenu(root, Selected())
			wow.menuEntry(root.entries, "Delete Ring").onClick()
			t.equal(#radial.Rings(), count, "not yet")
			t.ok(Shown("This can't be undone"), "asks")
			t.ok(wow.click("Delete"), "Delete")
			t.equal(#radial.Rings(), count - 1, "deleted")
			t.equal(bindings["ALT-Q"], nil, "its key is free")
		end)

		t.test("Settings, under the rings, opens Radial Menus' settings", function()
			t.ok(wow.click("Settings"), "the button")
			t.ok(NraKitOptionsFrame:IsShown(), "NraKit's settings")
			NraKitOptionsFrame:Hide()
			NraKitRingsFrame:Hide()
			t.noErrors()
		end)

		t.test("the old tap and after-use checkboxes become the new choices", function()
			local db = { radialMenusStayOpen = true, radialMenusKeepAfterUse = false }
			ns.modules.radialMenus:Migrate(db)
			t.equal(db.radialMenusOnTap, "open", "kept open after a tap")
			t.equal(db.radialMenusAfterUse, "close", "closes after use")
			t.equal(db.radialMenusStayOpen, nil, "the old one's gone")
		end)

		------------------------------------------------------------------------
		-- OPie
		------------------------------------------------------------------------

		t.test("Import from OPie: your rings, not OPie's own; only what it can do", function()
			t.ok(not radial.CanImportOPie(), "no OPie: no import")
			C_AddOns.IsAddOnLoaded = function(name)
				return name == "OPie"
			end
			OPie_SavedData = { PersistentStorage = { RingKeeper = {
				Mine = { name = "My Spells", hotkey = "ALT-W", limit = "MAGE",
					{ "spell", 116 }, { id = 1953 }, { id = "/cast [mod] {{spell:122}}; {{spell:116}}", caption = "Nova" },
					{ "ring", "Other" }, { "spell", 122, show = "[combat]" } },
				Taken = { name = "Taken Key", hotkey = "ALT-R", { "item", 6948 } },
				CommonTrades = { name = "Trade Skills", _u = "OPCCT", { id = 2259 } },
				OPieDeletedRings = { x = true },
			} } }
			t.ok(radial.CanImportOPie(), "OPie loaded: the button shows")
			local count = #radial.Rings()
			local report = radial.ImportOPie()
			t.equal(#report.rings, 2, "your two rings, not OPie's Trade Skills")
			t.equal(#radial.Rings(), count + 2, "added")
			local mine = radial.Rings()[count + 1]
			t.equal(mine.name, "My Spells", "named")
			t.equal(mine.key, "ALT-W", "its key")
			t.equal(mine.limit.class, "MAGE", "for mages, as in OPie")
			t.equal(#mine.slices, 4, "the ring-in-a-ring left out")
			t.equal(mine.slices[2].id, 1953, "a plain spell id")
			t.equal(mine.slices[3].text, "/cast [mod] Frost Nova; Frostbolt", "OPie's spell tokens written out")
			t.equal(mine.slices[3].label, "Nova", "its caption")
			t.equal(report.skipped[1], "My Spells: 1", "says what was left out")
			t.equal(mine.slices[4].showText, "[combat]", "its show-when condition kept")
			local taken = radial.Rings()[count + 2]
			t.equal(taken.key, nil, "Alt-R is Target Markers': no key")
			t.equal(report.noKey[1], "Taken Key", "said")
			t.equal(#radial.ImportOPie().rings, 0, "again: nothing new")
		end)
	end,
}
