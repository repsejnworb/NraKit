local _, ns = ...

-- Notify's chat trigger: someone (an NPC or a player) says something, or some words come up,
-- in the chat you pick. Rule fields: from (a name; empty for anyone), text (words the message
-- contains; empty for anything), channels = { npc = true, ... } (see CHANNELS).
--
-- Names and text compare in lower case with spaces squeezed; a first name alone matches a
-- player's "Firstname Surname". Colour codes and links are taken out of the message first, so
-- "[Linen Cloth]" is just its name. Text and names can be secret values (in instances, mostly):
-- those messages are skipped. Your own messages only fire a notification from you.

local notify = ns.notify

local CHANNELS = {
	{ key = "npc", label = "NPCs", tip = "What NPCs say, yell, emote and whisper. An NPC's say only reaches players close to it; a yell reaches the whole zone.",
		events = { "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_WHISPER", "RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER" } },
	{ key = "whisper", label = "Whispers", tip = "Players whispering you.", events = { "WHISPER" } },
	{ key = "nearby", label = "Say & Yell", tip = "Players saying, yelling or emoting near you.", events = { "SAY", "YELL", "EMOTE", "TEXT_EMOTE" } },
	{ key = "group", label = "Party & Raid", tip = "Your party, raid and instance chat, and raid warnings.",
		events = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" } },
	{ key = "guild", label = "Guild", tip = "Guild and officer chat.", events = { "GUILD", "OFFICER" } },
	{ key = "channels", label = "Channels", tip = "Trade, General, LookingForGroup and the other numbered channels.", events = { "CHANNEL" } },
	{ key = "system", label = "System", tip = "The game's own yellow lines, like a friend coming online. They have no sender.", events = { "SYSTEM" } },
}
-- How the heading says it: "Private Thorsen says", "Bob in Guild". Emotes already name who.
local HOW = {
	SAY = "says", MONSTER_SAY = "says", YELL = "yells", MONSTER_YELL = "yells",
	WHISPER = "whispers", MONSTER_WHISPER = "whispers", RAID_BOSS_WHISPER = "whispers",
	PARTY = "in Party", PARTY_LEADER = "in Party", RAID = "in Raid", RAID_LEADER = "in Raid",
	RAID_WARNING = "in a Raid Warning", INSTANCE_CHAT = "in Instance", INSTANCE_CHAT_LEADER = "in Instance",
	GUILD = "in Guild", OFFICER = "in Officer",
}

-- The colour that chat has in the chat window.
local function ChatColor(chatType, channelNumber)
	local info = type(ChatTypeInfo) == "table" and (ChatTypeInfo[chatType] or (channelNumber and ChatTypeInfo["CHANNEL" .. channelNumber]))
	if info and info.r then
		return { info.r, info.g, info.b }
	end
end

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- The message as it reads: colour codes and link markup taken out, spaces squeezed.
local function Plain(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
	return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- A player's name in chat can be "Firstname-Surname"; typed, "Firstname Surname" or just "Firstname".
local function NameKey(name)
	return notify.Normalize((name:gsub("%-", " ")))
end

local function NameMatches(sender, from)
	sender, from = NameKey(sender), NameKey(from)
	return sender == from or sender:sub(1, #from + 1) == from .. " "
end

local function IsMe(sender)
	local me = ns:PlayerName()
	return me ~= nil and NameKey(sender) == NameKey(me)
end

local function ChannelList(rule)
	local labels = {}
	for _, channel in ipairs(CHANNELS) do
		if rule.channels and rule.channels[channel.key] then
			table.insert(labels, channel.label)
		end
	end
	return #labels == #CHANNELS and "all chat" or table.concat(labels, ", ")
end

local function Check(rule, event, text, sender, _, _, _, _, _, channelNumber, channelName)
	if IsSecret(text) or IsSecret(sender) then
		ns:Debug("notify", "%s: secret message or sender, skipped", event)
		return nil
	end
	if type(text) ~= "string" then
		return nil
	end
	sender = type(sender) == "string" and sender or ""
	-- Your own messages only fire a notification from you (a test, say).
	if sender ~= "" and IsMe(sender) and not (rule.from and NameMatches(sender, rule.from)) then
		ns:Debug("notify", "%s: your own message, skipped for rule %s", event, tostring(rule.id))
		return nil
	end
	if rule.from and (sender == "" or not NameMatches(sender, rule.from)) then
		ns:Debug("notify", "%s: sender [%s] isn't [%s] (rule %s)", event, sender, rule.from, tostring(rule.id))
		return nil
	end
	local plain = Plain(text)
	if rule.text and not notify.Normalize(plain):find(notify.Normalize(rule.text), 1, true) then
		ns:Debug("notify", "%s: [%s] doesn't contain [%s] (rule %s)", event, plain, rule.text, tostring(rule.id))
		return nil
	end
	ns:Debug("notify", "%s from %s matched rule %s", event, sender, tostring(rule.id))
	local chatType = event:gsub("^CHAT_MSG_", "")
	local who = sender ~= "" and (sender:gsub("%-", " ")) or "System"
	local heading = who
	if chatType == "CHANNEL" and type(channelName) == "string" and not IsSecret(channelName) and channelName ~= "" then
		heading = who .. " in " .. channelName:gsub(" %- .*", "") -- "Trade - City": Trade
	elseif HOW[chatType] then
		heading = who .. " " .. HOW[chatType]
	end
	return {
		who = who,
		heading = heading,
		message = plain,
		color = ChatColor(chatType, type(channelNumber) == "number" and channelNumber or nil),
	}
end

notify.RegisterType({
	key = "chat",
	name = "Chat Message",
	order = 1,
	channels = CHANNELS,
	fields = {
		{ key = "from", kind = "text", label = "From", hint = "An NPC or player; empty for anyone", target = true },
		{ key = "text", kind = "text", label = "Contains", hint = "Words in the message; empty for anything" },
		{ key = "channels", kind = "chips", label = "In", choices = CHANNELS },
	},
	Defaults = function(rule)
		rule.channels = {}
		for _, channel in ipairs(CHANNELS) do
			rule.channels[channel.key] = true
		end
	end,
	Validate = function(rule)
		if not rule.from and not rule.text then
			return "Say who it's from, what it contains, or both."
		end
		if not next(rule.channels or {}) then
			return "Pick at least one kind of chat."
		end
	end,
	Events = function(rule)
		local events = {}
		for _, channel in ipairs(CHANNELS) do
			if rule.channels and rule.channels[channel.key] then
				for _, event in ipairs(channel.events) do
					table.insert(events, "CHAT_MSG_" .. event)
				end
			end
		end
		return events
	end,
	Check = Check,
	Describe = function(rule)
		local text
		if rule.from and rule.text then
			text = string.format("%s says \"%s\"", rule.from, rule.text)
		elseif rule.from then
			text = rule.from .. " says anything"
		else
			text = string.format("Anyone says \"%s\"", rule.text or "")
		end
		return text, ChannelList(rule)
	end,
})
