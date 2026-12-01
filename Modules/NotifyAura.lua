local _, ns = ...

-- Notify's aura trigger (a state): a buff or debuff on you, or your weapon's enchant (a
-- fishing lure, an oil, a poison), is gained, gone, or running out. Rule fields: on = "aura" |
-- "weapon", name (the aura's, as in its tooltip), when = "gained" | "gone" | "ending",
-- under = seconds (running out).
--
-- In combat (while auras are secret) the game won't say whether you have an aura: looking it up
-- by name or spell ID gives nothing for a secret one, which isn't the same as not having it.
-- So, like ForeverAuras, it's followed by its instance: while it can be read (out of combat)
-- its instance ID, spell ID, end time and duration are noted. In combat, the aura events still
-- list the instances removed and refreshed: one of ours removed is "gone"; refreshed (Battle
-- Shout cast again) ends a full duration from now; and the time left counts down from the end
-- time noted. A spell the game never keeps secret is simply looked up by its ID. Anything it
-- can't tell (an aura gained in combat) waits until it can. Running out and weapon enchants are
-- looked at as time passes (no event for a timer getting low, or a weapon enchant ending).

local notify = ns.notify

local MAINHAND = 16
local GONE_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local UNDER = { { 30, "30s" }, { 60, "1 min" }, { 120, "2 min" }, { 300, "5 min" } }

local icons = {} -- rule id -> the aura's icon, last seen (for "gone")
local MAX_SEEN = 300 -- aura names remembered for suggestions
local SPELL_CAP = 300 -- spell names kept from a search

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function Clock(seconds)
	if seconds >= 60 then
		return math.floor(seconds / 60 + 0.5) .. " min"
	end
	return math.floor(seconds) .. "s"
end

local function Subject(rule)
	return rule.on == "weapon" and "Weapon enchant" or (rule.name or "?")
end

-- Whether you have it (nil: can't tell now), how long it has left (nil: no end), its icon.
local tracked = {} -- rule id -> { instanceID, spellId, expiration, duration, icon, removed }

-- A loading screen (zoning, a boat): while it's up, and for a moment after, the game is still
-- rebuilding your auras, and asking for one can find nothing although you have it. Then the
-- answer is "can't tell yet" (not "gone"), and they're looked at again once it's settled.
local SETTLE = 3 -- seconds after entering the world
local GONE_GRACE = 2 -- seconds an aura must be missing before "gone" (a refresh can drop it for a moment)
local loading, settleUntil = false, 0

-- Whether auras are secret now (combat, an encounter): lookups then give nothing for them.
local function Restricted()
	if type(C_Secrets) == "table" and C_Secrets.ShouldAurasBeSecret then
		local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and not IsSecret(secret) then
			return secret == true
		end
		return true
	end
	return InCombatLockdown() == true
end
notify.AurasRestricted = Restricted

-- An aura's data that can be read (not secret).
local function Readable(data)
	return type(data) == "table" and not IsSecret(data) and not IsSecret(data.auraInstanceID)
		and not IsSecret(data.expirationTime) and not IsSecret(data.duration)
end

local function Note(track, data)
	track.instanceID, track.removed = data.auraInstanceID, false
	track.expiration, track.duration = data.expirationTime, data.duration
	if not IsSecret(data.spellId) then
		track.spellId = data.spellId
	end
	if not IsSecret(data.icon) then
		track.icon = data.icon
	end
end

local function Remaining(expiration)
	return (expiration or 0) > 0 and expiration - GetTime() or nil
end

-- Whether you have it (nil: can't tell now), how long it has left (nil: no end), its icon.
local function Find(rule)
	if loading or GetTime() < settleUntil then
		return nil
	end
	if rule.on == "weapon" then
		local info = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
			and C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND or MAINHAND)
		local icon = GetInventoryItemTexture("player", INVSLOT_MAINHAND or MAINHAND)
		if info then
			if IsSecret(info.remainingTimeMs) then
				return nil
			end
			return true, (info.remainingTimeMs or 0) / 1000, icon
		end
		return false, nil, icon
	end
	if not rule.name then
		return nil
	end
	local id = rule.id or 0
	tracked[id] = tracked[id] or {}
	local track = tracked[id]
	if not Restricted() then
		local data = C_UnitAuras.GetAuraDataBySpellName("player", rule.name, "HELPFUL")
			or C_UnitAuras.GetAuraDataBySpellName("player", rule.name, "HARMFUL")
		if not data then
			track.instanceID = nil
			return false
		end
		if not Readable(data) then
			return nil
		end
		Note(track, data)
		return true, Remaining(data.expirationTime), track.icon
	end
	-- Secret now. A spell that isn't kept secret can still be looked up by its ID.
	if track.spellId then
		local ok, data = pcall(C_UnitAuras.GetPlayerAuraBySpellID, track.spellId)
		if ok and Readable(data) then
			Note(track, data)
			return true, Remaining(data.expirationTime), track.icon
		end
	end
	if not track.instanceID then
		return nil -- you didn't have it when it could be read: can't tell
	end
	if track.removed then
		return false -- we saw it go
	end
	return true, Remaining(track.expiration), track.icon -- as far as we know: still there
end

-- An aura event: what happened to the instances being followed, then the aura rules look again.
-- In combat its lists can be secret, then nothing is learned from them.
local function OnAuraEvent(info)
	if type(info) == "table" and not IsSecret(info) and not IsSecret(info.removedAuraInstanceIDs)
		and not IsSecret(info.updatedAuraInstanceIDs) then
		for _, track in pairs(tracked) do
			if track.instanceID then
				for _, instanceID in ipairs(info.removedAuraInstanceIDs or {}) do
					if instanceID == track.instanceID then
						track.removed = true
					end
				end
				for _, instanceID in ipairs(info.updatedAuraInstanceIDs or {}) do
					-- Refreshed (cast again): a full duration from now, if we know how long.
					if instanceID == track.instanceID and Restricted() then
						track.expiration = (track.duration or 0) > 0 and GetTime() + track.duration or nil
					end
				end
			end
		end
	end
	notify.EvaluateType("aura")
end

------------------------------------------------------------------------------
-- Suggestions for the name as you type: on you now, seen on you before, then every spell
------------------------------------------------------------------------------

-- Every buff and debuff name that lands on any of your characters, with its icon (oldest first;
-- the oldest go past MAX_SEEN): NraKitDB.notifySeenAuras = { { name, icon }, ... }. Only while
-- Notify is on, and only the auras just added (not a look at all of them each time).
local seenIndex -- [lower-case name] = true

local function Seen()
	NraKitDB.notifySeenAuras = NraKitDB.notifySeenAuras or {}
	if not seenIndex then
		seenIndex = {}
		for _, entry in ipairs(NraKitDB.notifySeenAuras) do
			seenIndex[entry.name:lower()] = true
		end
	end
	return NraKitDB.notifySeenAuras
end

local function Remember(aura)
	local name, icon = aura and aura.name, aura and aura.icon
	if type(name) ~= "string" or IsSecret(name) or name == "" or IsSecret(icon) then
		return
	end
	local seen = Seen()
	if seenIndex[name:lower()] then
		return
	end
	seenIndex[name:lower()] = true
	table.insert(seen, { name = name, icon = icon })
	if #seen > MAX_SEEN then
		seenIndex[table.remove(seen, 1).name:lower()] = nil
	end
end

local watcher = CreateFrame("Frame")
-- The buffs and debuffs on you now: { { name, icon }, ... } (none while auras are secret:
-- reading them by index then raises an error).
local function OnYou()
	local list = {}
	if Restricted() then
		return list
	end
	for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
		for index = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, filter)
			if not ok or not aura then
				break
			end
			if type(aura.name) == "string" and not IsSecret(aura.name) and not IsSecret(aura.icon) then
				table.insert(list, { name = aura.name, icon = aura.icon })
			end
		end
	end
	return list
end
notify.AurasOnYou = OnYou

watcher:SetScript("OnEvent", function(_, event, unit, info)
	if event == "PLAYER_LEAVING_WORLD" then
		loading = true
		return
	elseif event == "PLAYER_ENTERING_WORLD" then
		loading, settleUntil = false, GetTime() + SETTLE
		C_Timer.After(SETTLE + 0.1, function()
			notify.EvaluateType("aura") -- settled: what's true now
		end)
		return
	end
	if unit ~= "player" then
		return
	end
	if type(info) == "table" and not IsSecret(info) then
		if not IsSecret(info.isFullUpdate) and info.isFullUpdate then
			for _, aura in ipairs(OnYou()) do
				Remember(aura)
			end
		end
		if not IsSecret(info.addedAuras) then
			for _, aura in ipairs(info.addedAuras or {}) do
				Remember(aura)
			end
		end
	end
	OnAuraEvent(info)
end)
notify.OnToggled(function(on)
	if on then
		watcher:RegisterUnitEvent("UNIT_AURA", "player")
		watcher:RegisterEvent("PLAYER_LEAVING_WORLD")
		watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
	else
		watcher:UnregisterEvent("UNIT_AURA")
		watcher:UnregisterEvent("PLAYER_LEAVING_WORLD")
		watcher:UnregisterEvent("PLAYER_ENTERING_WORLD")
	end
end)


-- The spell search for what's typed now (started as you type; results come in over frames).
local spellSearch -- { query, matches, done, share }
local listening -- the autocomplete to tell when more spells are found

local function SearchSpells(query)
	if spellSearch and spellSearch.query == query then
		return spellSearch
	end
	spellSearch = { query = query, matches = {}, share = 0 }
	local search = spellSearch
	ns.spellLookup.ScanNames(query, SPELL_CAP, function(matches, done, share)
		search.matches, search.done, search.share = matches, done, share
		if spellSearch == search and listening and listening:IsShown() then
			listening:Refresh()
		end
	end)
	return search
end

-- Stops searching (the form closed).
function notify.StopAuraSuggestions()
	ns.spellLookup.StopScan()
	spellSearch, listening = nil, nil
end

-- Suggestions for what's typed (lower case): on you, seen before, then spells (from 3
-- letters); each source in its own group, best matches first, a name only once.
local function Suggest(query, list)
	listening = list
	local items, used = {}, {}
	local function Add(source, note)
		local group = {}
		for _, entry in ipairs(source) do
			local lower = entry.name:lower()
			local rank = not used[lower] and ns.UI.MatchRank(lower, query)
			if rank then
				used[lower] = true
				table.insert(group, { text = entry.name, icon = entry.icon, note = note, rank = rank })
			end
		end
		table.sort(group, function(a, b)
			if a.rank ~= b.rank then
				return a.rank < b.rank
			end
			return a.text < b.text
		end)
		for _, item in ipairs(group) do
			table.insert(items, item)
		end
	end
	Add(OnYou(), "on you")
	local seen = {}
	for index = #Seen(), 1, -1 do -- newest first
		table.insert(seen, Seen()[index])
	end
	Add(seen, "seen before")
	local footer
	if #query >= 3 then
		local search = SearchSpells(query)
		local spellsFound = {}
		for _, match in pairs(search.matches) do
			table.insert(spellsFound, { name = match.name, icon = C_Spell.GetSpellTexture(match.id) })
		end
		Add(spellsFound, "spell")
		if not search.done then
			footer = string.format("Searching every spell... %d%%", math.floor((search.share or 0) * 100))
		end
	elseif #items == 0 then
		footer = "Type a third letter to search every spell"
	end
	return items, footer
end

notify.RegisterType({
	key = "aura",
	name = "Buff or Debuff",
	order = 3,
	state = true,
	tip = "A buff or debuff on you, or your weapon's enchant (a fishing lure), is gained, gone or running out.",
	fields = {
		{ key = "on", kind = "radio", label = "On", choices = {
			{ "aura", "A Buff or Debuff on You" },
			{ "weapon", "Your Weapon's Enchant", "A fishing lure, an oil, a poison: whatever is on your main hand for a while." },
		} },
		{ key = "name", kind = "text", label = "Name", hint = "As in its tooltip: Well Fed, Arcane Intellect...", suggest = Suggest, showIf = function(rule)
			return rule.on ~= "weapon"
		end },
		{ key = "when", kind = "radio", label = "When It's", choices = {
			{ "gone", "Gone" },
			{ "ending", "Running Out" },
			{ "gained", "Gained" },
		} },
		{ key = "under", kind = "radio", label = "Under", choices = UNDER, showIf = function(rule)
			return rule.when == "ending"
		end },
	},
	Defaults = function(rule)
		rule.once = false -- Well Fed is gone again next time too
		rule.on, rule.when, rule.under = "aura", "gone", 60
	end,
	Validate = function(rule)
		if rule.on ~= "weapon" and not rule.name then
			return "Type the buff or debuff's name."
		end
	end,
	-- Aura events come through the watcher above (it follows the instances first); after a
	-- fight, auras can be read again.
	Events = function(rule)
		return { rule.on == "weapon" and "UNIT_INVENTORY_CHANGED" or "PLAYER_REGEN_ENABLED" }
	end,
	Ticks = function(rule)
		return rule.on == "weapon" or rule.when == "ending"
	end,
	MinHold = function(rule)
		return rule.when == "gone" and GONE_GRACE or 0
	end,
	Test = function(rule)
		local has, remaining, icon = Find(rule)
		if has == nil then
			return nil
		end
		if icon then
			icons[rule.id or 0] = icon
		end
		local subject = Subject(rule)
		local ok, what
		if rule.when == "gained" then
			ok = has
			what = { who = subject, body = "You have it.", mood = "good" }
		elseif rule.when == "ending" then
			ok = has and remaining ~= nil and remaining <= (rule.under or 60)
			what = { who = subject .. ": " .. Clock(math.max(remaining or 0, 0)) .. " left", body = "Running out.", mood = "neutral",
				countdown = remaining and { endsAt = GetTime() + remaining, label = subject } }
		else
			ok = not has
			what = { who = subject .. " is gone", mood = "warning" }
		end
		what.tag = rule.on == "weapon" and "Weapon" or "Aura"
		what.icon = icon or icons[rule.id or 0] or GONE_ICON
		return ok, what
	end,
	Sentence = function(rule)
		local subject = rule.on == "weapon" and "your weapon's enchant" or notify.Gold(rule.name or "?")
		if rule.when == "gained" then
			return "you gain " .. subject
		elseif rule.when == "ending" then
			return string.format("%s has under %s left", subject, notify.Gold(Clock(rule.under or 60)))
		end
		return subject .. " is " .. notify.Gold("gone")
	end,
	-- Its icon: the weapon's, the aura's (seen on you, or the spell's), else a question mark.
	Icon = function(rule)
		if rule.on == "weapon" then
			return GetInventoryItemTexture("player", INVSLOT_MAINHAND or MAINHAND) or GONE_ICON
		end
		local track = tracked[rule.id or 0]
		if track and track.icon then
			return track.icon
		end
		local name = rule.name and rule.name:lower()
		for _, entry in ipairs(Seen()) do
			if entry.name:lower() == name then
				return entry.icon
			end
		end
		return rule.name and C_Spell.GetSpellTexture(rule.name) or GONE_ICON
	end,
	Mood = function(rule)
		return rule.when == "gone" and "warning" or rule.when == "gained" and "good" or "neutral"
	end,
	Sample = function(rule)
		local _, what = notify.Type("aura").Test(rule)
		return what or { who = Subject(rule) .. " is gone", tag = "Aura", mood = "warning", icon = GONE_ICON }
	end,
	Describe = function(rule)
		local subject = Subject(rule)
		if rule.when == "gained" then
			return subject .. " gained", nil
		elseif rule.when == "ending" then
			return string.format("%s under %s left", subject, Clock(rule.under or 60)), nil
		end
		return subject .. " is gone", nil
	end,
})
