local _, ns = ...

-- Notify's event trigger: moments the game doesn't alert you to. Rule fields:
-- events = { landed = true, ... } (any of EVENTS), item (looted: part of its name; empty for
-- any) and quality (looted: this and up), spell (cooldown ready: a spell or item's name).
--
-- Some keep track as they go (each notification its own): whether you're on a flight, which
-- quests are complete, the zone you're in, whether a cooldown is running. What's true when it
-- starts watching counts as seen, so logging in on a finished quest doesn't fire.

local notify = ns.notify

local QUEST_ICON = "Interface\\GossipFrame\\ActiveQuestIcon"
local QUALITIES = { { 0, "Any" }, { 2, "Uncommon+" }, { 3, "Rare+" }, { 4, "Epic+" } }

local EVENTS = {
	{ key = "landed", label = "Landed", phrase = "you land", tip = "A flight path ends.", events = { "PLAYER_CONTROL_GAINED" }, ticks = true },
	{ key = "combat", label = "Entered Combat", phrase = "you enter combat", tip = "Something attacks you (or you it): handy while AFK.", events = { "PLAYER_REGEN_DISABLED" } },
	{ key = "died", label = "Died", phrase = "you die", events = { "PLAYER_DEAD" } },
	{ key = "loot", label = "Looted", phrase = "you loot something", tip = "You loot an item: one by name, or of a quality and up.", events = { "CHAT_MSG_LOOT" } },
	{ key = "objective", label = "Quest Objective Done", phrase = "a quest objective is done", tip = "A quest objective is complete (8/8).", events = { "UI_INFO_MESSAGE" } },
	{ key = "questReady", label = "Quest Ready", phrase = "a quest is ready to turn in", tip = "A quest is ready to turn in.", events = { "QUEST_LOG_UPDATE" } },
	{ key = "zone", label = "Entered a Zone", phrase = "you enter a zone", tip = "Any zone or subzone. With Only In Zone, just that one.",
		events = { "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" } },
	{ key = "cooldown", label = "Cooldown Ready", phrase = "a cooldown is ready", tip = "A spell or item is ready again: Hearthstone, a profession cooldown.", ticks = true },
}

local tracks = {} -- rule id -> what it keeps track of

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function Track(rule)
	local id = rule.id or 0
	tracks[id] = tracks[id] or {}
	return tracks[id]
end

-- The start of a game message up to its "%s" (e.g. "You receive loot: ").
local function Before(format, fallback)
	local start = type(format) == "string" and format:match("^(.-)%%s")
	return start ~= nil and start ~= "" and start or fallback
end

-- An item you looted (not someone else in your group): its ID and link.
local function YourLoot(text)
	if type(text) ~= "string" or IsSecret(text) then
		return nil
	end
	local yours = false
	for _, format in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE }) do
		local start = Before(format)
		if start and text:sub(1, #start) == start then
			yours = true
		end
	end
	if not yours and not text:find("^You ") then
		return nil
	end
	local id = tonumber(text:match("|Hitem:(%d+)"))
	return id, text:match("|c%x+|Hitem:.-|h%[.-%]|h|r") or text:match("%[(.-)%]")
end

local function Looted(rule, text)
	local id, link = YourLoot(text)
	if not id then
		return nil
	end
	local name = text:match("%[(.-)%]") or ""
	if rule.item and not notify.Normalize(name):find(notify.Normalize(rule.item), 1, true) then
		return nil
	end
	local quality = C_Item.GetItemQualityByID(id)
	if (rule.quality or 0) > 0 and (quality == nil or quality < rule.quality) then
		return nil
	end
	return { who = link or name, body = "Looted.", tag = "Loot", mood = "good", icon = C_Item.GetItemIconByID(id) }
end

-- Newly complete quests since last time (the first time: none, just noted).
local function QuestReady(track)
	if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then
		return nil
	end
	local complete, newly = {}, nil
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and info.questID and C_QuestLog.IsComplete(info.questID) then
			complete[info.questID] = true
			if track.quests and not track.quests[info.questID] then
				newly = newly or info.title
			end
		end
	end
	track.quests = complete
	return newly
end

-- A spell's or item's cooldown is running (nil: can't tell; the global cooldown doesn't count).
local function CoolingDown(name)
	local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(name)
	if info then
		if not info.isActive then
			return false
		end
		if IsSecret(info.duration) then
			return nil
		end
		return info.duration > 1.5
	end
	local start, duration = C_Item.GetItemCooldown(name)
	if start == nil or IsSecret(duration) then
		return nil
	end
	return (duration or 0) > 1.5
end

local function CooldownIcon(name)
	local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(name)
	if not icon and C_Item.GetItemInfoInstant then
		local id = C_Item.GetItemInfoInstant(name)
		icon = id and C_Item.GetItemIconByID(id)
	end
	return icon
end

-- Suggestions for Cooldown Of: your spells (not passive), then the usable items you carry.
local function SuggestCooldown(query)
	local spells = {}
	if type(C_SpellBook) == "table" and C_SpellBook.GetNumSpellBookSkillLines then
		local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
			if info and not info.shouldHide then
				for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
					local item = C_SpellBook.GetSpellBookItemInfo(index, bank)
					if item and item.name and not item.isPassive and item.spellID then
						table.insert(spells, { name = item.name, icon = item.iconID })
					end
				end
			end
		end
	end
	local items, seen = {}, {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and info.itemID
			if id and not seen[id] and C_Item.GetItemSpell(id) then
				seen[id] = true
				local name = C_Item.GetItemNameByID(id)
				if name then
					table.insert(items, { name = name, icon = info.iconFileID })
				end
			end
		end
	end
	return notify.Suggest(query, { { entries = spells, note = "spell" }, { entries = items, note = "item" } })
end

local function Check(rule, event, arg1, arg2)
	local on, track = rule.events or {}, Track(rule)
	if on.landed and (event == "NRAKIT_TICK" or event == "PLAYER_CONTROL_GAINED") then
		local flying = UnitOnTaxi("player") == true
		local landed = track.flying and not flying
		track.flying = flying
		if landed then
			local place = GetSubZoneText()
			return { who = "Landed", body = (place ~= "" and place or GetZoneText()), tag = "Flight", mood = "good",
				icon = "Interface\\Icons\\Ability_Mount_Gryphon_01" }
		end
	end
	if on.cooldown and event == "NRAKIT_TICK" and rule.spell then
		local cooling = CoolingDown(rule.spell)
		if cooling ~= nil then
			local ready = track.cooling and not cooling
			track.cooling = cooling
			if ready then
				return { who = rule.spell .. " is ready", tag = "Cooldown", mood = "good", icon = CooldownIcon(rule.spell) }
			end
		end
	end
	if on.combat and event == "PLAYER_REGEN_DISABLED" then
		return { who = "In combat!", tag = "Combat", mood = "warning", icon = "Interface\\Icons\\Ability_DualWield" }
	end
	if on.died and event == "PLAYER_DEAD" then
		return { who = "You died", tag = "Death", mood = "warning", icon = "Interface\\Icons\\Ability_Rogue_FeignDeath" }
	end
	if on.loot and event == "CHAT_MSG_LOOT" then
		return Looted(rule, arg1)
	end
	if on.objective and event == "UI_INFO_MESSAGE" and type(arg2) == "string" and not IsSecret(arg2) then
		local done, needed = arg2:match("(%d+)/(%d+)")
		if done and done == needed and tonumber(needed) > 0 then
			return { who = "Objective done", body = arg2, tag = "Quest", mood = "good", icon = QUEST_ICON }
		end
	end
	if on.questReady and event == "QUEST_LOG_UPDATE" then
		local title = QuestReady(track)
		if title then
			return { who = "Quest ready to turn in", body = title, tag = "Quest", mood = "good", icon = QUEST_ICON }
		end
	end
	if on.zone and event:find("^ZONE_CHANGED") then
		local place = GetSubZoneText()
		place = place ~= "" and place or GetZoneText()
		local entered = track.zone ~= nil and place ~= track.zone
		track.zone = place
		if entered then
			return { who = "Entered " .. place, tag = "Zone", mood = "neutral", icon = "Interface\\Icons\\INV_Misc_Map_01" }
		end
	end
	return nil
end

notify.RegisterType({
	key = "event",
	name = "Event",
	order = 4,
	tip = "A moment the game doesn't alert you to: landing, being attacked, dying, a loot, a quest done, a zone, a cooldown ready.",
	fields = {
		{ key = "events", kind = "chips", label = "Events", choices = EVENTS },
		{ key = "item", kind = "text", label = "Item", hint = "Part of its name; empty for any", suggest = function(query)
			return notify.SuggestItem(query)
		end, showIf = function(rule)
			return rule.events and rule.events.loot
		end },
		{ key = "quality", kind = "radio", label = "Quality", choices = QUALITIES, showIf = function(rule)
			return rule.events and rule.events.loot
		end },
		{ key = "spell", kind = "text", label = "Cooldown Of", hint = "A spell or item: Hearthstone, Transmute...", suggest = SuggestCooldown, showIf = function(rule)
			return rule.events and rule.events.cooldown
		end },
	},
	Defaults = function(rule)
		rule.events, rule.quality = { landed = true }, 0
	end,
	Validate = function(rule)
		if not next(rule.events or {}) then
			return "Pick at least one event."
		end
		if rule.events.cooldown and not rule.spell then
			return "Say which spell or item's cooldown."
		end
	end,
	Events = function(rule)
		local list = {}
		for _, each in ipairs(EVENTS) do
			if rule.events and rule.events[each.key] then
				for _, event in ipairs(each.events or {}) do
					table.insert(list, event)
				end
			end
		end
		return list
	end,
	Ticks = function(rule)
		return rule.events ~= nil and (rule.events.landed or rule.events.cooldown) == true
	end,
	Check = Check,
	Sentence = function(rule)
		local phrases = {}
		for _, each in ipairs(EVENTS) do
			if rule.events and rule.events[each.key] then
				local phrase = notify.Gold(each.phrase)
				if each.key == "loot" then
					local quality = ""
					for _, entry in ipairs(QUALITIES) do
						if entry[1] == rule.quality and entry[1] > 0 then
							quality = " (" .. entry[2] .. ")"
						end
					end
					phrase = notify.Gold("you loot " .. (rule.item or "something") .. quality)
				elseif each.key == "cooldown" and rule.spell then
					phrase = notify.Gold(rule.spell .. " is ready")
				end
				table.insert(phrases, phrase)
			end
		end
		return #phrases > 0 and notify.Join(phrases) or "something happens"
	end,
	Icon = function(rule)
		local icons = {
			landed = "Interface\\Icons\\Ability_Mount_Gryphon_01", combat = "Interface\\Icons\\Ability_DualWield",
			died = "Interface\\Icons\\Ability_Rogue_FeignDeath", loot = "Interface\\Icons\\INV_Misc_Bag_10",
			objective = QUEST_ICON, questReady = QUEST_ICON, zone = "Interface\\Icons\\INV_Misc_Map_01",
			cooldown = rule.spell and CooldownIcon(rule.spell) or "Interface\\Icons\\INV_Misc_Rune_01",
		}
		for _, each in ipairs(EVENTS) do
			if rule.events and rule.events[each.key] then
				return icons[each.key]
			end
		end
		return icons.landed
	end,
	Mood = function(rule)
		local events = rule.events or {}
		return (events.combat or events.died) and "warning" or "good"
	end,
	Sample = function(rule)
		local samples = {
			landed = { who = "Landed", body = "Booty Bay", tag = "Flight", mood = "good", icon = "Interface\\Icons\\Ability_Mount_Gryphon_01" },
			combat = { who = "In combat!", tag = "Combat", mood = "warning", icon = "Interface\\Icons\\Ability_DualWield" },
			died = { who = "You died", tag = "Death", mood = "warning", icon = "Interface\\Icons\\Ability_Rogue_FeignDeath" },
			loot = { who = "|cffa335ee[Black Lotus]|r", body = "Looted.", tag = "Loot", mood = "good", icon = 134400 },
			objective = { who = "Objective done", body = "Kobold Vermin slain: 8/8", tag = "Quest", mood = "good", icon = QUEST_ICON },
			questReady = { who = "Quest ready to turn in", body = "Kobold Camp Cleanup", tag = "Quest", mood = "good", icon = QUEST_ICON },
			zone = { who = "Entered Booty Bay", tag = "Zone", icon = "Interface\\Icons\\INV_Misc_Map_01" },
			cooldown = { who = (rule.spell or "Hearthstone") .. " is ready", tag = "Cooldown", mood = "good", icon = CooldownIcon(rule.spell or "Hearthstone") },
		}
		for _, each in ipairs(EVENTS) do
			if rule.events and rule.events[each.key] then
				return samples[each.key]
			end
		end
		return samples.landed
	end,
	Describe = function(rule)
		local labels = {}
		for _, each in ipairs(EVENTS) do
			if rule.events and rule.events[each.key] then
				local label = each.label
				if each.key == "loot" then
					label = label .. (rule.item and (" " .. rule.item) or "")
					for _, quality in ipairs(QUALITIES) do
						if quality[1] == rule.quality and quality[1] > 0 then
							label = label .. " (" .. quality[2] .. ")"
						end
					end
				elseif each.key == "cooldown" and rule.spell then
					label = rule.spell .. " Ready"
				end
				table.insert(labels, label)
			end
		end
		return table.concat(labels, ", "), nil
	end,
})
