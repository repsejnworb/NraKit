local _, ns = ...

-- Notify's value trigger (a state): a number about you is at least or at most an amount
-- ("free bag slots at most 2"; "health at least 100% and mana at least 100%": rested up).
-- Rule fields: lines = { { value = <VALUES key>, op = "atLeast" | "atMost", amount = number,
-- param = "what it's about" (an item, a faction, a profession)?, paramID = its ID? }, ... }:
-- up to MAX_LINES, all must be true. It fires when they become true (see Notify.lua).
--
-- Each value reads itself (and says what it's out of, for the card's meter). A value that's a
-- secret right now (health in combat, maybe) can't be told, so the rule waits until it can.

local notify = ns.notify

local MAX_LINES = 3
local STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- a / b * 100, or nil when either can't be read.
local function Percent(a, b)
	if a == nil or b == nil or IsSecret(a) or IsSecret(b) or b == 0 then
		return nil
	end
	return a / b * 100
end

local function StandingLabel(reaction)
	return _G["FACTION_STANDING_LABEL" .. reaction] or STANDINGS[reaction] or tostring(reaction)
end

-- The item a line is about, from what was typed: a link, an ID or a name the game knows.
local function ItemID(text)
	local id = tonumber(text) or tonumber(text:match("item:(%d+)"))
	if not id and C_Item and C_Item.GetItemInfoInstant then
		id = C_Item.GetItemInfoInstant(text)
	end
	return id
end

-- Your factions: those in your reputation list now, and every one seen there before (a group
-- folded away hides its factions from the list): NraKitDB.notifyFactions = { [name] = factionID }.
local function Factions()
	NraKitDB.notifyFactions = NraKitDB.notifyFactions or {}
	local known = NraKitDB.notifyFactions
	if C_Reputation and C_Reputation.GetNumFactions then
		for index = 1, C_Reputation.GetNumFactions() do
			local data = C_Reputation.GetFactionDataByIndex(index)
			if data and type(data.name) == "string" and not data.isHeader and data.factionID then
				known[data.name] = data.factionID
			end
		end
	end
	return known
end

local function FactionID(name)
	local wanted = notify.Normalize(name)
	for factionName, id in pairs(Factions()) do
		if notify.Normalize(factionName) == wanted then
			return id
		end
	end
end

-- Your skills (professions, weapon skills...): { [name] = skillID }.
local function Skills()
	local skills = {}
	if C_SkillInfo and C_SkillInfo.GetNumSkillLines then
		for index = 1, C_SkillInfo.GetNumSkillLines() do
			local info = C_SkillInfo.GetSkillLineInfo(index)
			if info and type(info.name) == "string" and not info.isHeader then
				skills[info.name] = info.skillID
			end
		end
	end
	return skills
end

local function SkillID(name)
	local wanted = notify.Normalize(name)
	for skillName, id in pairs(Skills()) do
		if notify.Normalize(skillName) == wanted then
			return id
		end
	end
end

-- Suggestions from a { [name] = id } list for what's typed, best matches first.
local function SuggestFrom(list, query)
	local items = {}
	for name in pairs(list) do
		local rank = ns.UI.MatchRank(name:lower(), query)
		if rank then
			table.insert(items, { text = name, rank = rank })
		end
	end
	table.sort(items, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.text < b.text
	end)
	return items
end

-- { key, label, events, Read(line) -> value?, outOf? (for the meter), format(value) -> text,
--   icon, param = { label, hint, Resolve(text) -> id? , unknown = message }?,
--   choices = { { value, label }, ... }? (the amount is picked, not typed), op/amount defaults }
local VALUES = {
	{ key = "health", label = "Health %", phrase = "your health is", events = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }, icon = "Interface\\Icons\\Spell_Nature_Rejuvenation",
		Read = function()
			return Percent(UnitHealth("player"), UnitHealthMax("player")), 100
		end },
	{ key = "power", label = "Mana or power %", phrase = "your mana (or power) is", events = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }, icon = "Interface\\Icons\\INV_Drink_07",
		Read = function()
			return Percent(UnitPower("player"), UnitPowerMax("player")), 100
		end },
	{ key = "bagSlots", label = "Free bag slots", phrase = "your free bag slots are", events = { "BAG_UPDATE_DELAYED" }, icon = "Interface\\Icons\\INV_Misc_Bag_08", percent = false,
		Read = function()
			local free, total = 0, 0
			for bag = 0, NUM_BAG_SLOTS or 4 do
				local slots, family = C_Container.GetContainerNumFreeSlots(bag)
				if slots and (family or 0) == 0 then -- not profession bags
					free = free + slots
					total = total + (C_Container.GetContainerNumSlots(bag) or 0)
				end
			end
			return free, total
		end },
	{ key = "durability", label = "Lowest durability %", phrase = "your lowest durability is", events = { "UPDATE_INVENTORY_DURABILITY" }, icon = "Interface\\Icons\\Trade_BlackSmithing",
		Read = function()
			local lowest = 100
			for slot = 1, 18 do
				local current, maximum = GetInventoryItemDurability(slot)
				local percent = Percent(current, maximum)
				if percent and percent < lowest then
					lowest = percent
				end
			end
			return lowest, 100
		end },
	{ key = "gold", label = "Gold", phrase = "your gold is", events = { "PLAYER_MONEY" }, icon = "Interface\\Icons\\INV_Misc_Coin_01", percent = false,
		Read = function()
			return math.floor(GetMoney() / 10000)
		end },
	{ key = "item", label = "Count of an item", phrase = "your count of %s is", events = { "BAG_UPDATE_DELAYED" }, percent = false,
		param = { label = "Item", hint = "Name, ID or shift-click it in", Resolve = ItemID,
			unknown = "The game doesn't know that item yet: shift-click it in, or use its ID.", Suggest = function(query)
				return notify.SuggestItem(query)
			end },
		Read = function(line)
			return line.paramID and C_Item.GetItemCount(line.paramID) or nil
		end,
		Icon = function(line)
			return line.paramID and C_Item.GetItemIconByID(line.paramID)
		end },
	{ key = "level", label = "Level", phrase = "your level is", events = { "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED" }, icon = "Interface\\Icons\\Spell_Holy_SurgeOfLight", percent = false,
		Read = function()
			return UnitLevel("player")
		end },
	{ key = "xp", label = "XP % of this level", phrase = "your XP (of this level) is", events = { "PLAYER_XP_UPDATE" }, icon = "Interface\\Icons\\INV_Misc_Book_09",
		Read = function()
			return Percent(UnitXP("player"), UnitXPMax("player")), 100
		end },
	{ key = "rested", label = "Rested XP %", phrase = "your rested XP is", events = { "UPDATE_EXHAUSTION", "PLAYER_XP_UPDATE" }, icon = "Interface\\Icons\\Spell_Nature_Sleep",
		Read = function()
			return Percent(GetXPExhaustion() or 0, UnitXPMax("player")), 150
		end },
	{ key = "reputation", label = "Reputation", phrase = "your standing with %s is", events = { "UPDATE_FACTION" }, icon = "Interface\\Icons\\INV_Misc_Note_02", percent = false,
		param = { label = "Faction", hint = "A faction: Timbermaw Hold...", Resolve = FactionID,
			unknown = "No faction by that name in your reputation list.", Suggest = function(query)
				return SuggestFrom(Factions(), query)
			end },
		choices = function()
			local list = {}
			for reaction = 1, 8 do
				list[reaction] = { reaction, StandingLabel(reaction) }
			end
			return list
		end,
		defaultAmount = 5,
		format = StandingLabel,
		Read = function(line)
			local data = line.paramID and C_Reputation.GetFactionDataByID(line.paramID)
			if data and not IsSecret(data.reaction) then
				return data.reaction, 8
			end
		end },
	{ key = "skill", label = "Profession skill", phrase = "your %s skill is", events = { "SKILL_LINES_CHANGED" }, icon = "Interface\\Icons\\INV_Misc_Book_11", percent = false,
		param = { label = "Profession", hint = "Mining, First Aid...", Resolve = SkillID,
			unknown = "You don't have a profession by that name.", Suggest = function(query)
				return SuggestFrom(Skills(), query)
			end },
		Read = function(line)
			local info = line.paramID and C_SkillInfo.GetSkillLineInfoByID(line.paramID)
			if info and not IsSecret(info.rank) then
				return info.rank, info.maxRank
			end
		end },
}
local BY_KEY = {}
for _, value in ipairs(VALUES) do
	BY_KEY[value.key] = value
end

local function Format(value, amount)
	if value.format then
		return value.format(amount)
	end
	return value.percent == false and tostring(math.floor(amount)) or (math.floor(amount) .. "%")
end

-- "Free bag slots at most 2", "Reputation with Timbermaw Hold at least Friendly".
local function LineText(line)
	local value = BY_KEY[line.value]
	if not value then
		return "?"
	end
	local subject = value.label
	if value.param and line.param then
		subject = value.key == "item" and ("Count of " .. line.param) or (value.label .. " with " .. line.param)
		if value.key == "skill" then
			subject = line.param .. " skill"
		end
	end
	return string.format("%s %s %s", subject, line.op == "atMost" and "at most" or "at least", Format(value, line.amount or 0))
end

-- "your free bag slots are at most 2".
local function LinePhrase(line)
	local value = BY_KEY[line.value]
	if not value then
		return "?"
	end
	local phrase = value.phrase:format(notify.Gold(line.param or "?"))
	return string.format("%s %s %s", phrase, line.op == "atMost" and "at most" or "at least", notify.Gold(Format(value, line.amount or 0)))
end

local function Compare(line, reading)
	if line.op == "atMost" then
		return reading <= (line.amount or 0)
	end
	return reading >= (line.amount or 0)
end

notify.RegisterType({
	key = "value",
	name = "Value",
	order = 2,
	state = true,
	tip = "A number about you: health, mana, free bag slots, durability, gold, an item count, level, XP, reputation, a profession.",
	values = VALUES,
	fields = {
		{ key = "lines", kind = "lines", label = "Value", max = MAX_LINES },
	},
	Defaults = function(rule)
		rule.once = false -- "bags nearly full" is something you want each time
		rule.lines = { { value = "bagSlots", op = "atMost", amount = 2 } }
	end,
	-- A new line (Add Line in the form).
	NewLine = function()
		return { value = "health", op = "atLeast", amount = 100 }
	end,
	Validate = function(rule)
		if not rule.lines or #rule.lines == 0 then
			return "Add at least one line."
		end
		for _, line in ipairs(rule.lines) do
			local value = BY_KEY[line.value]
			if not value then
				return "Pick a value."
			end
			if type(line.amount) ~= "number" then
				return "Type a number for " .. value.label .. "."
			end
			if value.param then
				if not line.param or line.param == "" then
					return "Say which " .. value.param.label:lower() .. "."
				end
				line.paramID = value.param.Resolve(line.param)
				if not line.paramID then
					return value.param.unknown
				end
			end
		end
	end,
	Events = function(rule)
		local events, seen = {}, {}
		for _, line in ipairs(rule.lines or {}) do
			for _, event in ipairs(BY_KEY[line.value] and BY_KEY[line.value].events or {}) do
				if not seen[event] then
					seen[event] = true
					table.insert(events, event)
				end
			end
		end
		return events
	end,
	Test = function(rule)
		local all, meters, labels = true, {}, {}
		for _, line in ipairs(rule.lines or {}) do
			local value = BY_KEY[line.value]
			if not value then
				return nil
			end
			local reading, outOf = value.Read(line)
			if reading == nil then
				ns:Debug("notify", "rule %s: %s can't be read now", tostring(rule.id), value.label)
				return nil
			end
			all = all and Compare(line, reading)
			table.insert(labels, (value.label:gsub(" %%$", "")))
			table.insert(meters, {
				label = (value.label:gsub(" %%$", "")),
				fraction = reading / math.max(outOf or line.amount or 1, 1),
				text = Format(value, reading),
				color = line.op == "atMost" and { 1, 0.35, 0.3 } or { 0.3, 0.85, 0.35 },
			})
		end
		local first = rule.lines[1]
		if not first then
			return nil
		end
		local value = BY_KEY[first.value]
		local warning = false
		for _, line in ipairs(rule.lines) do
			warning = warning or line.op == "atMost"
		end
		return all, {
			who = #rule.lines == 1 and LineText(first) or table.concat(labels, " and "),
			tag = "Value",
			mood = warning and "warning" or "good",
			icon = value.Icon and value.Icon(first) or value.icon,
			meters = meters,
		}
	end,
	Sentence = function(rule)
		local parts = {}
		for _, line in ipairs(rule.lines or {}) do
			table.insert(parts, LinePhrase(line))
		end
		return notify.Join(parts, "and")
	end,
	Icon = function(rule)
		local first = rule.lines and rule.lines[1]
		local value = first and BY_KEY[first.value]
		return value and (value.Icon and value.Icon(first) or value.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
	end,
	Mood = function(rule)
		for _, line in ipairs(rule.lines or {}) do
			if line.op == "atMost" then
				return "warning"
			end
		end
		return "good"
	end,
	Sample = function(rule)
		local ok, what = notify.Type("value").Test(rule)
		return ok ~= nil and what or { who = (notify.Describe(rule)), tag = "Value", mood = "warning" }
	end,
	Describe = function(rule)
		local parts = {}
		for _, line in ipairs(rule.lines or {}) do
			table.insert(parts, LineText(line))
		end
		return table.concat(parts, " and "), nil
	end,
})

notify.ValueFormat = Format
