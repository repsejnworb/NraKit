local _, ns = ...

-- Notify: alerts you when something you asked about happens ("Private Thorsen says anything",
-- "someone says LF tank"). Each notification is a rule: a trigger (what to watch for), whether
-- it fires once (then moves to Done, where it can be re-armed) or every time (with a cooldown),
-- and optionally only in a zone or only on one character.
--
-- Rules live in NraKitDB.notifyRules (account-wide), oldest first:
--   { id, type = "chat", once = true, cooldown = seconds? (every time; default 60),
--     zone = "Elwynn Forest"?, character = "Firstname Surname"?,
--     done = true?, firedAt = time()?, fired = "what fired it"?, ...the trigger's own fields }
--
-- Triggers are plug-ins (NotifyChat.lua is the first): notify.RegisterType{
--   key, name, order,
--   fields = { { key, kind = "text" | "chips", label, hint, choices, button }, ... }  (the editor)
--   Defaults(rule)                fills a new rule's fields
--   Validate(rule) -> message?    what's missing, or nil
--   Events(rule) -> { event, ... } what it listens to
--   Check(rule, event, ...) -> what   it fired (nil: it didn't): { who = "Private Thorsen",
--                                     heading = "Private Thorsen says", message, color = { r, g, b }? }
--   Describe(rule) -> text, where?               the list's two lines
-- }
-- Only the events the armed rules need are registered, so a type with no rules costs nothing.
-- While the module is off, /nra notify opens a window that says so (with a button to turn it
-- on); quick adds still add, and open it.

local module = {
	key = "notify",
	section = "Trackers & Reminders",
	name = "Notify",
	description = "Alerts you when something happens: an NPC or player says something, or a word comes up in chat. Each notification fires once (then waits in Done to be re-armed) or every time. /nra notify opens the list.",
	default = false,
	options = {
		{
			key = "notifySound",
			header = "Alerts",
			name = "Play a sound",
			description = "Play a sound when a notification fires.",
			default = true,
		},
		{
			key = "notifySoundChoice",
			parent = "notifySound",
			type = "sound",
			name = "Sound",
			description = "Which sound to play when a notification fires.",
			default = "kit:RAID_WARNING",
		},
		{
			key = "notifyScreen",
			name = "Show on screen",
			description = "Show who said what in the middle of the screen.",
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

ns:RegisterDebug("notify", "Notify: what each notification checked and why it fired or didn't")

local types, typeOrder = {}, {}
local byEvent = {} -- event -> { rule, ... } (armed rules for this character)
local lastAlert = {} -- rule id -> GetTime() of its last alert
local eventFrame = CreateFrame("Frame")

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
	if not ns:IsModuleEnabled(module.key) then
		ns:Debug("notify", "Notify is off: listening to nothing")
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
		end
	end
	local count = 0
	for _ in pairs(byEvent) do
		count = count + 1
	end
	ns:Debug("notify", "%d notifications, listening to %d events", #notify.Rules(), count)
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

local MAX_SHOWN_LENGTH = 60 -- characters of the message on screen (all of it is in chat and Done)
local DEFAULT_COOLDOWN = 60
notify.DEFAULT_COOLDOWN = DEFAULT_COOLDOWN

local function Hex(color)
	return string.format("|cff%02x%02x%02x", color[1] * 255, color[2] * 255, color[3] * 255)
end

-- The message on screen: in quotes, in its chat's colour, cut short if long.
local function Quote(what)
	local message = what.message or ""
	if #message > MAX_SHOWN_LENGTH then
		message = message:sub(1, MAX_SHOWN_LENGTH - 3):gsub("%s*%S*$", "") .. "..."
	end
	return Hex(what.color or { 1, 1, 1 }) .. "\"" .. message .. "\"|r"
end
notify.Quote = Quote

-- The alert: sound, message, chat line, taskbar flash (each an option). The message is two
-- lines: who said it, small and gold, then what they said, large, in that chat's colour.
local function Alert(rule, what)
	if ns:GetOption("notifySound") then
		ns.sounds.PlayOption("notifySoundChoice", "kit:RAID_WARNING")
	end
	if ns:GetOption("notifyScreen") then
		ns.toast.Show({
			style = "big",
			heading = what.heading,
			headingColor = ns.UI.GOLD,
			text = Quote(what),
			icon = "Interface\\ChatFrame\\UI-ChatConversationIcon",
			duration = 10,
			key = "notify" .. (rule.id or ""),
		})
	end
	if ns:GetOption("notifyChat") then
		local line = "|cffffd100" .. what.heading .. ":|r " .. Hex(what.color or { 1, 1, 1 }) .. (what.message or "") .. "|r"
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
	rule.fired = what.who .. ": " .. (what.message or "")
	if rule.once then
		rule.done = true
	end
	ns:Debug("notify", "rule %s fired: %s", tostring(rule.id), rule.fired)
	Alert(rule, what)
	Changed()
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local rules = byEvent[event]
	if not rules then
		return
	end
	ns:Debug("notify", "%s: %d to check", event, #rules)
	-- A copy: a once rule firing changes the lists.
	for _, rule in ipairs({ unpack(rules) }) do
		if rule.zone and not InZone(rule.zone) then
			ns:Debug("notify", "rule %s: not in %s", tostring(rule.id), rule.zone)
		elseif not rule.done then
			local what = types[rule.type].Check(rule, event, ...)
			if what then
				Fire(rule, what)
			end
		end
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
		Changed()
	end
end

function notify.Remove(id)
	local _, index = notify.Find(id)
	if index then
		table.remove(notify.Rules(), index)
		lastAlert[id] = nil
		Changed()
	end
end

-- Back from Done: waiting again.
function notify.Rearm(id)
	local rule = notify.Find(id)
	if rule then
		rule.done = nil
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
	summary = "Notify: an alert when an NPC or player says something, or a word comes up in chat",
	usage = {
		"/nra notify - open the list (add, edit, re-arm)",
		"/nra notify from - when your target says anything (once)",
		"/nra notify from <name> - when that NPC or player says anything (once)",
		"/nra notify text <words> - when anyone says those words in chat (once)",
		"/nra notify list - print the list",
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
		OpenList() -- it says Notify is off, with a button to turn it on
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
ns:RegisterPreview("notify", "Notify: the alert when a notification fires (message and sound)", function()
	Alert({}, { who = "Private Thorsen", heading = "Private Thorsen says", message = "Time for my patrol. I'll be back shortly.",
		color = { 1, 1, 0.62 } })
end)

function module:OnInitialize()
	ns:RegisterSlashCommand("notify", OnSlashCommand, HELP)
	Rebuild()
end

function module:OnEnabledChanged()
	Changed() -- the window says whether it's on
end

ns:RegisterModule(module)
