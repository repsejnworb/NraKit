local _, ns = ...

-- Notify: alerts you when something you asked about happens ("Private Thorsen says anything",
-- "someone says LF tank"). Each notification is a rule: a trigger (what to watch for), whether
-- it fires once (then moves to Done, where it can be re-armed) or every time (with a cooldown),
-- and optionally only in a zone or only on one character.
--
-- Rules live in NraKitDB.notifyRules (account-wide), oldest first:
--   { id, type = "chat", once = true, cooldown = seconds? (every time; default 60),
--     sound = "kit:..." | "none" | nil (nil: the sound in Notify's options), note = "..."?,
--     showFor = seconds? (how long its card shows; nil: Notify's option),
--     conditions = { afk = true | false, combat = ..., ... }? (see CONDITIONS: all must hold),
--     zone = "Elwynn Forest"?, character = "Firstname Surname"?,
--     done = true?, firedAt = time()?, fired = "what fired it"?, ...the trigger's own fields }
--
-- Triggers are plug-ins (NotifyChat, NotifyValue, NotifyAura, NotifyEvent): notify.RegisterType{
--   key, name, order, tip,
--   fields = { { key, kind, label, hint, ... }, ... }   the editor (see NotifyWindow.lua)
--   Defaults(rule)                fills a new rule's fields
--   Validate(rule) -> message?    what's missing, or nil
--   Events(rule) -> { event, ... } what it listens to
--   Ticks(rule) -> bool?          also looked at twice a second (time passing: a buff running out)
--   Describe(rule) -> text, where?               the list's two lines
--   Sentence(rule) -> text        what it waits for, read back in words ("Private Thorsen says
--                                 anything in NPC chat"; notify.Gold marks what was picked)
--   Sample(rule) -> what          a made-up alert for Preview Alert
--   Icon(rule) -> texture, Mood(rule) -> mood   its picture and colour in the list
--  An event trigger (something happened: a message, landing) has
--   Check(rule, event, ...) -> what   it happened (nil: it didn't; event "NRAKIT_TICK" on ticks).
--   It runs on every one of its events (to keep track, e.g. of being on a flight), and fires
--   only while the zone and conditions hold.
--  A state trigger (state = true: something is true, like bags nearly full) has
--   Test(rule) -> true | false | nil (can't tell now: secret, not loaded), what
--   MinHold(rule) -> seconds?     at least this long true before it fires, whatever "For at
--                                 least" says (a buff gone: not for a moment's drop)
--   It fires when it becomes true (with the zone and conditions, and for at least rule.hold
--   seconds), not again until it has been false; true when it starts watching (logging in,
--   just saved) counts as already seen.
--  what = { who (the card's title), heading? (the chat line's, else who), message? (said:
--   quoted), body? (what happened), color? (the message's), mood?, tag?, npcID?, icon?,
--   iconCoords?, whoColor?, meters?, countdown? (see Toast.lua) }
-- Only the events the armed rules need are registered, so a type with no rules costs nothing.
-- While the module is off, /nra notify opens a window that says so (with a button to turn it
-- on); quick adds still add, and open it.

local module = {
	key = "notify",
	section = "Trackers & Reminders",
	name = "Notifications",
	stage = "beta",
	debugName = "notify",
	description = "Alerts you when something happens that you asked about: an NPC or player says something, a value is reached (bags nearly full, health and mana back), a buff runs out, you land, something attacks you, a loot, a quest done, a cooldown ready. Each fires once (then waits in Done to be re-armed) or every time, only when you want (while AFK...). /nra notify opens the list.",
	default = false,
	options = {
		{
			key = "notifySound",
			header = "Alerts",
			name = "Play a sound",
			description = "Play a sound when a notification fires. A notification can have its own sound instead (in its form), which plays even with this off.",
			default = true,
		},
		{
			key = "notifySoundChoice",
			parent = "notifySound",
			type = "sound",
			name = "Sound",
			description = "The sound for notifications that don't have their own.",
			default = "kit:RAID_WARNING",
		},
		{
			key = "notifyScreen",
			name = "Show a card on screen",
			description = "Show a card at the top of the screen with who said what (an NPC's face, talking). How cards look, how long they stay and where they go: the Alerts & Toasts options.",
			default = true,
		},
		{
			key = "notifyChat",
			name = "Print in chat",
			description = "Print a line in chat with what happened.",
			default = true,
		},
		{
			key = "notifyFlash",
			name = "Flash the game's taskbar icon",
			description = "Flash the game's icon in the taskbar/dock when a notification fires while the game is in the background.",
			default = true,
		},
	},
}

local notify = {}
ns.notify = notify

ns:RegisterDebug("notify", "Notifications: what each notification checked and why it fired or didn't")

local types, typeOrder = {}, {}
local byEvent = {} -- event -> { rule, ... } (armed rules for this character)
local stateRules = {} -- the armed state rules
local tickRules = {} -- the armed rules looked at twice a second
local states = {} -- rule id -> { on = bool, since = GetTime(), seen = bool } (state rules)
local lastAlert = {} -- rule id -> GetTime() of its last alert
local eventFrame = CreateFrame("Frame")
local ticker = CreateFrame("Frame")
ticker:Hide()
local TICK = 0.5
local Evaluate

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

function notify.RegisterType(triggerType)
	types[triggerType.key] = triggerType
	table.insert(typeOrder, triggerType)
	table.sort(typeOrder, function(a, b)
		return (a.order or 0) < (b.order or 0)
	end)
end

function notify.Type(key)
	return types[key]
end

function notify.Types()
	return typeOrder
end

function notify.Rules()
	NraKitDB.notifyRules = NraKitDB.notifyRules or {}
	return NraKitDB.notifyRules
end

function notify.Find(id)
	for index, rule in ipairs(notify.Rules()) do
		if rule.id == id then
			return rule, index
		end
	end
end

-- Lower case, any run of spaces as one, trimmed: what's typed and what's said compare alike
-- ("Time for my patrol.  I'll be back" has two spaces).
function notify.Normalize(text)
	return (text:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- The zone (or subzone) you're in matches the rule's.
local function InZone(zone)
	zone = notify.Normalize(zone)
	for _, get in ipairs({ GetZoneText, GetRealZoneText, GetSubZoneText }) do
		local current = get()
		if type(current) == "string" and not IsSecret(current) and notify.Normalize(current) == zone then
			return true
		end
	end
	return false
end

-- Conditions any notification can have ("only while AFK"): each true or false, all must hold.
-- { key, yes = label, no = label, Test() -> bool }; the labels finish "Only when ...".
local CONDITIONS = {
	{ key = "afk", yes = "While AFK", no = "While not AFK", Test = function()
		return UnitIsAFK("player") == true
	end },
	{ key = "combat", yes = "In combat", no = "Out of combat", Test = function()
		return UnitAffectingCombat("player") == true
	end },
	{ key = "resting", yes = "Resting (inn or city)", no = "Not resting", Test = function()
		return IsResting() == true
	end },
	{ key = "group", yes = "In a group", no = "Solo", Test = function()
		return IsInGroup() == true
	end },
	{ key = "mounted", yes = "Mounted", no = "Not mounted", Test = function()
		return IsMounted() == true
	end },
	{ key = "taxi", yes = "On a flight path", no = "Not on a flight path", Test = function()
		return UnitOnTaxi("player") == true
	end },
}
notify.CONDITIONS = CONDITIONS

-- The label for a rule's condition (e.g. "While AFK").
function notify.ConditionLabel(key, value)
	for _, condition in ipairs(CONDITIONS) do
		if condition.key == key then
			return value and condition.yes or condition.no
		end
	end
	return key
end

-- Whether all of a rule's conditions hold now (and the first that doesn't).
local function ConditionsMet(rule)
	for _, condition in ipairs(CONDITIONS) do
		local wanted = rule.conditions and rule.conditions[condition.key]
		if wanted ~= nil and condition.Test() ~= wanted then
			return false, condition.key
		end
	end
	return true
end

-- A rule for this character (or all of them).
function notify.ForMe(rule)
	return not rule.character or rule.character == ns:PlayerName()
end

------------------------------------------------------------------------------
-- Listening
------------------------------------------------------------------------------

-- Registers just the events the armed rules (for this character) need.
local function Rebuild()
	for event in pairs(byEvent) do
		eventFrame:UnregisterEvent(event)
	end
	wipe(byEvent)
	wipe(stateRules)
	wipe(tickRules)
	eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
	if not ns:IsModuleEnabled(module.key) then
		ticker:Hide()
		ns:Debug("notify", "Notifications is off: listening to nothing")
		return
	end
	for _, rule in ipairs(notify.Rules()) do
		local triggerType = types[rule.type]
		if triggerType and not rule.done and notify.ForMe(rule) then
			for _, event in ipairs(triggerType.Events(rule)) do
				if not byEvent[event] then
					byEvent[event] = {}
					eventFrame:RegisterEvent(event)
				end
				table.insert(byEvent[event], rule)
			end
			if triggerType.state then
				table.insert(stateRules, rule)
			end
			if triggerType.Ticks and triggerType.Ticks(rule) then
				table.insert(tickRules, rule)
			end
		end
	end
	-- State rules look again when you enter the world (what's true then counts as seen).
	if #stateRules > 0 then
		eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
	end
	for _, rule in ipairs(stateRules) do
		Evaluate(rule)
	end
	ticker:SetShown(#tickRules > 0 or ticker:IsShown())
	local count = 0
	for _ in pairs(byEvent) do
		count = count + 1
	end
	ns:Debug("notify", "%d notifications, listening to %d events", #notify.Rules(), count)
end

-- Parts of Notify that listen for themselves (Buff or Debuff's memory of auras): told when the
-- feature is turned on or off (and at login).
local toggled = {}
function notify.OnToggled(callback)
	table.insert(toggled, callback)
end

local function Toggled()
	local on = ns:IsModuleEnabled(module.key)
	for _, callback in ipairs(toggled) do
		callback(on)
	end
end

------------------------------------------------------------------------------
-- Suggestions as you type (every field that names a game thing has them)
------------------------------------------------------------------------------

-- Suggestions for what's typed (lower case) from several sources, in order: { { entries =
-- { { name, icon? }, ... }, note = "seen before" }, ... }; each source's best matches first
-- (UI.MatchRank), a name only once. Returns the items for UI.AttachAutocomplete.
function notify.Suggest(query, sources)
	local items, used = {}, {}
	for _, source in ipairs(sources) do
		local group = {}
		for _, entry in ipairs(source.entries or {}) do
			local lower = type(entry.name) == "string" and entry.name:lower()
			local rank = lower and not used[lower] and ns.UI.MatchRank(lower, query)
			if rank then
				used[lower] = true
				table.insert(group, { text = entry.name, icon = entry.icon, note = source.note, rank = rank })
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
	return items
end

-- A remembered list of names (zones you've been in, NPCs who spoke near you), newest last,
-- at most `cap`: NraKitDB[key] = { { name, icon? }, ... }. Returns add(name, icon), list().
function notify.Memory(key, cap)
	local index
	local function List()
		NraKitDB[key] = NraKitDB[key] or {}
		if not index then
			index = {}
			for _, entry in ipairs(NraKitDB[key]) do
				index[entry.name:lower()] = true
			end
		end
		return NraKitDB[key]
	end
	local function Add(name, icon)
		if type(name) ~= "string" or name == "" or (issecretvalue and issecretvalue(name)) then
			return
		end
		local list = List()
		if index[name:lower()] then
			return
		end
		index[name:lower()] = true
		table.insert(list, { name = name, icon = icon })
		if #list > cap then
			index[table.remove(list, 1).name:lower()] = nil
		end
	end
	return Add, List
end

-- Newest first (a memory's list is oldest first).
function notify.Newest(list)
	local reversed = {}
	for index = #list, 1, -1 do
		table.insert(reversed, list[index])
	end
	return reversed
end

-- Zones you've been in (for Only When's zone, and Entered a Zone), remembered while
-- Notifications is on; and the zone and subzone you're in now.
local RememberZone, Zones = notify.Memory("notifySeenZones", 300)
local zoneWatcher = CreateFrame("Frame")
zoneWatcher:SetScript("OnEvent", function()
	RememberZone(GetRealZoneText())
	RememberZone(GetSubZoneText())
end)

function notify.SuggestZone(query)
	local here = {}
	for _, zone in ipairs({ GetSubZoneText(), GetRealZoneText() }) do
		if type(zone) == "string" and zone ~= "" then
			table.insert(here, { name = zone })
		end
	end
	return notify.Suggest(query, {
		{ entries = here, note = "here" },
		{ entries = notify.Newest(Zones()), note = "been there" },
	})
end

-- The form closed: let go of what suggesting built (Lookup's lower-case names, unless the
-- Lookup window is using them).
function notify.ReleaseSuggestions()
	local window = _G.NraKitItemLookupFrame
	if ns.itemLookup and ns.itemLookup.Release and not (window and window:IsShown()) then
		ns.itemLookup.Release()
	end
end

-- Items for a name field: in your bags, then every item Lookup has named (from 3 letters).
function notify.SuggestItem(query)
	local bags, seen = {}, {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local id = info and info.itemID
			if id and not seen[id] then
				seen[id] = true
				local name = C_Item.GetItemNameByID(id)
				if name then
					table.insert(bags, { name = name, icon = info.iconFileID })
				end
			end
		end
	end
	local sources = { { entries = bags, note = "in your bags" } }
	if #query >= 3 and ns.itemLookup and ns.itemLookup.Search then
		local known = {}
		for _, match in ipairs(ns.itemLookup.Search(query, 30)) do
			table.insert(known, { name = match.name, icon = C_Item.GetItemIconByID(match.id or match.itemID) })
		end
		table.insert(sources, { entries = known, note = "item" })
	end
	return notify.Suggest(query, sources)
end

-- Rules changed (added, edited, fired, removed): listen again and redraw the list.
local function Changed()
	Rebuild()
	if notify.onChanged then
		notify.onChanged()
	end
end
notify.Changed = Changed

local function OpenList()
	if ns.OpenNotify then
		ns:OpenNotify(true)
	end
end

local DEFAULT_COOLDOWN = 60
notify.DEFAULT_COOLDOWN = DEFAULT_COOLDOWN

local function Hex(color)
	return string.format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

-- The message on the card: in quotes, in its chat's colour (the card shows up to 3 lines).
local function Quote(what)
	return Hex(what.color or { 1, 1, 1 }) .. "\"" .. (what.message or "") .. "\"|r"
end
notify.Quote = Quote

-- The sound a notification plays: its own, else the one in Notify's options (if that's on).
local function PlaySoundFor(rule)
	if rule.sound and rule.sound ~= "default" then
		ns.sounds.Play(rule.sound)
	elseif ns:GetOption("notifySound") then
		ns.sounds.PlayOption("notifySoundChoice", "kit:RAID_WARNING")
	end
end

-- How long a notification's card shows: its own time, else Alerts'.
function notify.ShowFor(rule)
	return rule.showFor or ns.toast.DefaultDuration()
end

-- Notify's cards are NraKit's alert cards (Toast.lua), always cards.
notify.card = {
	Show = function(spec)
		spec.card = true
		ns.toast.Show(spec)
	end,
	Shown = function()
		return ns.toast.Cards()
	end,
	Move = function()
		ns.toast.Move()
	end,
}

local function CardSpec(rule, what)
	return {
		duration = notify.ShowFor(rule),
		mood = what.mood,
		npcID = what.npcID,
		icon = what.icon,
		iconCoords = what.iconCoords,
		title = what.who,
		titleColor = what.whoColor,
		tag = what.tag,
		body = what.message and Quote(what) or what.body,
		meters = what.meters,
		countdown = what.countdown,
		note = rule.note,
	}
end

-- The alert: sound, card, chat line, taskbar flash (each an option).
local function Alert(rule, what)
	PlaySoundFor(rule)
	if ns:GetOption("notifyScreen") then
		notify.card.Show(CardSpec(rule, what))
	end
	if ns:GetOption("notifyChat") then
		local line = "|cffffd100" .. (what.heading or what.who) .. "|r"
		if what.message then
			line = line .. ": " .. Hex(what.color or { 1, 1, 1 }) .. what.message .. "|r"
		elseif what.body then
			line = line .. ": " .. what.body
		end
		if rule.once then
			line = line .. " |cff808080(moved to Done)|r"
		end
		ns:Print(line)
	end
	if ns:GetOption("notifyFlash") then
		FlashClientIcon()
	end
end

-- A rule's trigger happened: alert, and a once rule goes to Done.
local function Fire(rule, what)
	local now = GetTime()
	if not rule.once and lastAlert[rule.id] and now - lastAlert[rule.id] < (rule.cooldown or DEFAULT_COOLDOWN) then
		ns:Debug("notify", "rule %s fired again within its cooldown: quiet", tostring(rule.id))
		return
	end
	lastAlert[rule.id] = now
	rule.firedAt = time()
	local detail = what.message or what.body
	rule.fired = detail and (what.who .. ": " .. detail) or what.who
	if rule.once then
		rule.done = true
	end
	ns:Debug("notify", "rule %s fired: %s", tostring(rule.id), rule.fired)
	Alert(rule, what)
	Changed()
end

-- Whether the rule's zone and conditions hold now (logging why not).
local function Holds(rule)
	if rule.zone and not InZone(rule.zone) then
		ns:Debug("notify", "rule %s: not in %s", tostring(rule.id), rule.zone)
		return false
	end
	local met, failed = ConditionsMet(rule)
	if not met then
		ns:Debug("notify", "rule %s: not %s", tostring(rule.id), notify.ConditionLabel(failed, rule.conditions[failed]))
	end
	return met
end

-- A state rule: fires when its test (with the zone and conditions) becomes true and has
-- stayed true for rule.hold seconds; then not again until it has been false.
function Evaluate(rule)
	if rule.done then
		return
	end
	local ok, what = types[rule.type].Test(rule)
	if ok == nil then
		return -- can't tell now: what we knew stands
	end
	ok = ok and Holds(rule)
	local state = states[rule.id]
	if not state then
		states[rule.id] = { on = ok, seen = ok } -- true already when we start: seen
		ns:Debug("notify", "rule %s starts %s", tostring(rule.id), ok and "true (seen)" or "false")
		return
	end
	if not ok then
		state.on, state.seen = false, false
		return
	end
	if not state.on then
		state.on, state.since, state.seen = true, GetTime(), false
	end
	if state.seen then
		return
	end
	local triggerType = types[rule.type]
	local hold = math.max(rule.hold or 0, triggerType.MinHold and triggerType.MinHold(rule) or 0)
	if GetTime() - state.since >= hold then
		state.seen = true
		Fire(rule, what)
	else
		ticker:Show() -- to fire once it has held long enough
	end
end

-- Every armed state rule of a type looks again (e.g. after an aura event its type handled).
function notify.EvaluateType(typeKey)
	for _, rule in ipairs({ unpack(stateRules) }) do
		if rule.type == typeKey then
			Evaluate(rule)
		end
	end
end

-- One rule, one event: a state rule looks again, an event rule checks it.
local function Dispatch(rule, event, ...)
	if rule.done then
		return
	end
	local triggerType = types[rule.type]
	if triggerType.state then
		-- Unit events come for every unit; only yours matter.
		if event:sub(1, 5) == "UNIT_" and (...) ~= "player" then
			return
		end
		Evaluate(rule)
	else
		local what = triggerType.Check(rule, event, ...)
		if what and Holds(rule) then
			Fire(rule, what)
		end
	end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_ENTERING_WORLD" then
		for _, rule in ipairs({ unpack(stateRules) }) do
			Evaluate(rule)
		end
	end
	local rules = byEvent[event]
	if not rules then
		return
	end
	ns:Debug("notify", "%s: %d to check", event, #rules)
	-- A copy: a once rule firing changes the lists.
	for _, rule in ipairs({ unpack(rules) }) do
		Dispatch(rule, event, ...)
	end
end)

-- Twice a second while anything needs time to pass: rules that tick, and state rules waiting
-- to have held long enough.
local sinceTick = 0
ticker:SetScript("OnUpdate", function(self, elapsed)
	sinceTick = sinceTick + elapsed
	if sinceTick < TICK then
		return
	end
	sinceTick = 0
	for _, rule in ipairs({ unpack(tickRules) }) do
		Dispatch(rule, "NRAKIT_TICK")
	end
	local waiting = false
	for _, rule in ipairs({ unpack(stateRules) }) do
		local state = states[rule.id]
		if state and state.on and not state.seen then
			Evaluate(rule)
			waiting = waiting or (states[rule.id] and states[rule.id].on and not states[rule.id].seen)
		end
	end
	if #tickRules == 0 and not waiting then
		self:Hide()
	end
end)

------------------------------------------------------------------------------
-- Changing the list
------------------------------------------------------------------------------

-- A new rule of a type, with its defaults (not added yet).
function notify.New(typeKey)
	local rule = { type = typeKey, once = true }
	local triggerType = types[typeKey]
	if triggerType and triggerType.Defaults then
		triggerType.Defaults(rule)
	end
	return rule
end

-- What's missing for this rule to work (nil: it's fine).
function notify.Validate(rule)
	local triggerType = types[rule.type]
	if not triggerType then
		return "Pick what to watch for."
	end
	return triggerType.Validate and triggerType.Validate(rule)
end

function notify.Add(rule)
	NraKitDB.notifyNextID = (NraKitDB.notifyNextID or 0) + 1
	rule.id = NraKitDB.notifyNextID
	table.insert(notify.Rules(), rule)
	Changed()
	return rule
end

-- Puts an edited copy in the rule's place (armed again: what it waits for may have changed).
function notify.Replace(id, edited)
	local _, index = notify.Find(id)
	if index then
		edited.id, edited.done = id, nil
		notify.Rules()[index] = edited
		states[id] = nil
		Changed()
	end
end

function notify.Remove(id)
	local _, index = notify.Find(id)
	if index then
		table.remove(notify.Rules(), index)
		lastAlert[id], states[id] = nil, nil
		Changed()
	end
end

-- Back from Done: waiting again.
function notify.Rearm(id)
	local rule = notify.Find(id)
	if rule then
		rule.done, states[id] = nil, nil
		Changed()
	end
end

function notify.ClearDone()
	local rules = notify.Rules()
	for index = #rules, 1, -1 do
		if rules[index].done then
			table.remove(rules, index)
		end
	end
	Changed()
end

-- What a notification's alert will look like (the form's Preview Alert): its card and sound,
-- with made-up content.
function notify.PreviewAlert(rule)
	local triggerType = types[rule.type]
	local what = triggerType and triggerType.Sample and triggerType.Sample(rule) or { who = (notify.Describe(rule)) }
	PlaySoundFor(rule)
	notify.card.Show(CardSpec(rule, what))
end

-- Picked words in a sentence, in gold.
function notify.Gold(text)
	return "|cffffd100" .. tostring(text) .. "|r"
end

local function LowerFirst(text)
	return text:sub(1, 1):lower() .. text:sub(2)
end

-- "a, b or c" (or "and").
function notify.Join(list, word)
	if #list <= 1 then
		return list[1] or ""
	end
	return table.concat(list, ", ", 1, #list - 1) .. " " .. (word or "or") .. " " .. list[#list]
end

-- The whole notification in words: "Alert me every time Private Thorsen says anything in NPC
-- chat, while not AFK, in Elwynn Forest."
function notify.Sentence(rule)
	local triggerType = types[rule.type]
	if not triggerType then
		return ""
	end
	local how = rule.once and "once" or (triggerType.state and "each time" or "every time")
	local text = "Alert me " .. notify.Gold(how) .. " when " .. (triggerType.Sentence and triggerType.Sentence(rule) or (notify.Describe(rule)))
	if triggerType.state and (rule.hold or 0) > 0 then
		text = text .. " for at least " .. notify.Gold(notify.FormatCooldown(rule.hold))
	end
	local conditions = {}
	for _, condition in ipairs(CONDITIONS) do
		local wanted = rule.conditions and rule.conditions[condition.key]
		if wanted ~= nil then
			table.insert(conditions, notify.Gold(LowerFirst(wanted and condition.yes or condition.no)))
		end
	end
	if #conditions > 0 then
		text = text .. ", " .. notify.Join(conditions, "and")
	end
	if rule.zone then
		text = text .. ", in " .. notify.Gold(rule.zone)
	end
	if rule.character then
		text = text .. ", on " .. notify.Gold(rule.character) .. " only"
	end
	if not rule.once then
		text = text .. " (at most every " .. notify.FormatCooldown(rule.cooldown or DEFAULT_COOLDOWN) .. ")"
	end
	return text .. "."
end

-- "30s", "5 min", "1 hour".
function notify.FormatCooldown(seconds)
	if seconds < 60 then
		return seconds .. "s"
	elseif seconds < 3600 then
		return math.floor(seconds / 60) .. " min"
	end
	local hours = math.floor(seconds / 3600)
	return hours .. (hours == 1 and " hour" or " hours")
end

-- The list's lines for a rule: what it waits for, and where (channels, zone, character).
function notify.Describe(rule)
	local triggerType = types[rule.type]
	if not triggerType then
		return "Unknown notification", nil
	end
	local text, where = triggerType.Describe(rule)
	local parts = { rule.once and "Once" or ("Every time, at most every " .. notify.FormatCooldown(rule.cooldown or DEFAULT_COOLDOWN)) }
	if where then
		table.insert(parts, where)
	end
	for _, condition in ipairs(CONDITIONS) do
		local wanted = rule.conditions and rule.conditions[condition.key]
		if wanted ~= nil then
			table.insert(parts, wanted and condition.yes or condition.no)
		end
	end
	if rule.zone then
		table.insert(parts, "in " .. rule.zone)
	end
	if rule.character then
		table.insert(parts, "only " .. rule.character)
	end
	return text, table.concat(parts, " · ")
end

------------------------------------------------------------------------------
-- /nra notify
------------------------------------------------------------------------------

local HELP = {
	summary = "Notifications: an alert when something happens (an NPC speaks, bags nearly full, a buff runs out...)",
	usage = {
		"/nra notify - open the list (add, edit, re-arm)",
		"/nra notify from - when your target says anything (once)",
		"/nra notify from <name> - when that NPC or player says anything (once)",
		"/nra notify text <words> - when anyone says those words in chat (once)",
		"/nra notify list - print the list",
		"/nra notify move - move where the alerts show",
		"/nra notify remove <#> - remove one (its number in the list)",
	},
}

local function List()
	local rules = notify.Rules()
	if #rules == 0 then
		ns:Print("No notifications. Add one with /nra notify.")
		return
	end
	for index, rule in ipairs(rules) do
		local text, where = notify.Describe(rule)
		ns:Print(string.format("%d. %s%s |cff808080(%s)|r", index, rule.done and "|cff808080[Done]|r " or "", text, where))
	end
end

-- Your target's name ("Firstname Surname" for players), unless the game keeps it secret.
local function TargetName()
	if not UnitExists("target") then
		return nil
	end
	local name, surname = UnitName("target")
	if not name or IsSecret(name) then
		return nil
	end
	if surname and not IsSecret(surname) and surname ~= "" then
		name = name .. " " .. surname
	end
	return name, not UnitIsPlayer("target")
end

local function AddFromCommand(field, value, isNPC)
	local rule = notify.New("chat")
	rule[field] = value
	if isNPC then
		rule.channels = { npc = true }
	end
	notify.Add(rule)
	local text, where = notify.Describe(rule)
	ns:Print(string.format("Added: %s |cff808080(%s)|r", text, where))
	if not ns:IsModuleEnabled(module.key) then
		OpenList() -- it says Notifications is off, with a button to turn it on
	end
end

local function OnSlashCommand(input)
	input = strtrim(input or "")
	local command, rest = input:match("^(%S+)%s*(.-)$")
	command = command and command:lower()
	if input == "" then
		if ns.OpenNotify then
			ns:OpenNotify()
		end
	elseif command == "from" then
		if rest ~= "" then
			AddFromCommand("from", rest)
		else
			local name, isNPC = TargetName()
			if name then
				AddFromCommand("from", name, isNPC)
			else
				ns:Print("Target someone first, or type their name: /nra notify from <name>.")
			end
		end
	elseif command == "text" and rest ~= "" then
		AddFromCommand("text", rest)
	elseif command == "list" then
		List()
	elseif command == "move" then
		notify.card.Move()
	elseif command == "remove" or command == "rm" or command == "del" then
		local rule = notify.Rules()[tonumber(rest) or 0]
		if rule then
			notify.Remove(rule.id)
			ns:Print("Removed: " .. (notify.Describe(rule)))
		else
			ns:Print("No notification number " .. rest .. ". /nra notify list shows them.")
		end
	else
		for _, line in ipairs(HELP.usage) do
			ns:Print(line)
		end
	end
end

-- /nra preview notify: the alert for a made-up notification.
ns:RegisterPreview("notify", "Notifications: the alert when a notification fires (message and sound)", function()
	Alert({ note = "Your own note shows here" }, { who = "Hogger", heading = "Hogger yells", tag = "NPC · Yell", npcID = 448,
		message = "More bones to gnaw on...", color = { 1, 0.25, 0.25 } })
end)

notify.OnToggled(function(on)
	for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED" }) do
		if on then
			zoneWatcher:RegisterEvent(event)
		else
			zoneWatcher:UnregisterEvent(event)
		end
	end
end)

function module:OnInitialize()
	ns:RegisterSlashCommand("notify", OnSlashCommand, HELP)
	ns:RegisterSlashCommand("notifications", OnSlashCommand, HELP)
	Rebuild()
	Toggled()
end

function module:OnEnabledChanged()
	Changed() -- the window says whether it's on
	Toggled()
end

ns:RegisterModule(module)
