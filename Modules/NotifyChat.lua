local _, ns = ...

-- Notify's chat trigger: someone (an NPC or a player) says something, or some words come up,
-- in the chat you pick. Both can be empty: any message in that chat (any whisper while AFK). Rule fields: from (a name; empty for anyone), text (words the message
-- contains; empty for anything), channels = { npc = true, ... } (see CHANNELS).
--
-- Names and text compare in lower case with spaces squeezed; a first name alone matches a
-- player's "Firstname Surname". Colour codes and links are taken out of the message first, so
-- "[Linen Cloth]" is just its name. Text and names can be secret values (in instances, mostly):
-- those messages are skipped. Your own messages only fire a notification from you, except
-- whispers to yourself.

local notify = ns.notify

local CHANNELS = {
	{ key = "npc", label = "NPCs", phrase = "NPC chat", tip = "What NPCs say, yell, emote and whisper. An NPC's say only reaches players close to it; a yell reaches the whole zone.",
		events = { "MONSTER_SAY", "MONSTER_YELL", "MONSTER_EMOTE", "MONSTER_WHISPER", "RAID_BOSS_EMOTE", "RAID_BOSS_WHISPER" } },
	{ key = "whisper", label = "Whispers", phrase = "a whisper", tip = "Players whispering you.", events = { "WHISPER" } },
	{ key = "say", label = "Say", phrase = "say", tip = "Players saying something near you.", events = { "SAY" } },
	{ key = "yell", label = "Yell", phrase = "a yell", tip = "Players yelling (it reaches further than say).", events = { "YELL" } },
	{ key = "emote", label = "Emote", phrase = "an emote", tip = "Players' emotes near you: typed (/e) or built in (/wave).", events = { "EMOTE", "TEXT_EMOTE" } },
	{ key = "group", label = "Party & Raid", phrase = "party or raid chat", tip = "Your party, raid and instance chat, and raid warnings.",
		events = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" } },
	{ key = "guild", label = "Guild", phrase = "guild chat", tip = "Guild and officer chat.", events = { "GUILD", "OFFICER" } },
	{ key = "channels", label = "Channels", phrase = "a channel (Trade...)", tip = "Trade, General, LookingForGroup and the other numbered channels.", events = { "CHANNEL" } },
	{ key = "system", label = "System", phrase = "a System message", tip = "The game's own yellow lines, like a friend coming online. They have no sender.", events = { "SYSTEM" } },
}
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- How the heading says it: "Private Thorsen says", "Bob in Guild". Emotes already name who.
local HOW = {
	SAY = "says", MONSTER_SAY = "says", YELL = "yells", MONSTER_YELL = "yells",
	WHISPER = "whispers", MONSTER_WHISPER = "whispers", RAID_BOSS_WHISPER = "whispers",
	PARTY = "in Party", PARTY_LEADER = "in Party", RAID = "in Raid", RAID_LEADER = "in Raid",
	RAID_WARNING = "in a Raid Warning", INSTANCE_CHAT = "in Instance", INSTANCE_CHAT_LEADER = "in Instance",
	GUILD = "in Guild", OFFICER = "in Officer",
}

-- The card's tag: where it was said.
local TAGS = {
	MONSTER_SAY = "NPC · Say", MONSTER_YELL = "NPC · Yell", MONSTER_EMOTE = "NPC · Emote", MONSTER_WHISPER = "NPC · Whisper",
	RAID_BOSS_EMOTE = "Boss · Emote", RAID_BOSS_WHISPER = "Boss · Whisper",
	SAY = "Say", YELL = "Yell", EMOTE = "Emote", TEXT_EMOTE = "Emote", WHISPER = "Whisper",
	PARTY = "Party", PARTY_LEADER = "Party", RAID = "Raid", RAID_LEADER = "Raid", RAID_WARNING = "Raid Warning",
	INSTANCE_CHAT = "Instance", INSTANCE_CHAT_LEADER = "Instance", GUILD = "Guild", OFFICER = "Officer", SYSTEM = "System",
}
local WHISPER_ICON = "Interface\\ChatFrame\\UI-ChatWhisperIcon"
local SYSTEM_ICON = "Interface\\ChatFrame\\UI-ChatIcon-Blizz"
local CLASS_ICONS = "Interface\\TargetingFrame\\UI-Classes-Circles"

-- The NPC's ID from the sender's GUID (nil for players, or when it's secret).
local function NpcID(guid)
	if type(guid) ~= "string" or IsSecret(guid) then
		return nil
	end
	local unitType, _, _, _, _, npcID = strsplit("-", guid)
	if unitType == "Creature" or unitType == "Vehicle" then
		return tonumber(npcID)
	end
end

-- A player's class ("WARRIOR") from their GUID, if the game says.
local function PlayerClass(guid)
	if type(guid) ~= "string" or IsSecret(guid) or not guid:find("^Player%-") or not GetPlayerInfoByGUID then
		return nil
	end
	local _, class = GetPlayerInfoByGUID(guid)
	if type(class) == "string" and not IsSecret(class) then
		return class
	end
end

-- The colour that chat has in the chat window.
local function ChatColor(chatType, channelNumber)
	local info = type(ChatTypeInfo) == "table" and (ChatTypeInfo[chatType] or (channelNumber and ChatTypeInfo["CHANNEL" .. channelNumber]))
	if info and info.r then
		return { info.r, info.g, info.b }
	end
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

-- Say, yell and emote were one choice ("Say & Yell") before: a notification with it gets all
-- three, so it fires as it did.
local function Upgrade(rule)
	local channels = rule.channels
	if channels and channels.nearby then
		channels.nearby = nil
		channels.say, channels.yell, channels.emote = true, true, true
	end
end

local function Check(rule, event, text, sender, _, _, _, _, _, channelNumber, channelName, _, _, guid)
	if IsSecret(text) or IsSecret(sender) then
		ns:Debug("notify", "%s: secret message or sender, skipped", event)
		return nil
	end
	if type(text) ~= "string" then
		return nil
	end
	sender = type(sender) == "string" and sender or ""
	-- Your own messages (your "LF tank" in Trade) only fire a notification from you, but a
	-- whisper to yourself is always on purpose (testing one).
	if sender ~= "" and event ~= "CHAT_MSG_WHISPER" and IsMe(sender) and not (rule.from and NameMatches(sender, rule.from)) then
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
	-- NPC emotes say who with "%s" ("%s attempts to run away in fear!").
	if chatType:find("^MONSTER_") or chatType:find("^RAID_BOSS_") then
		plain = plain:gsub("%%s", function()
			return who
		end)
	end
	local heading, tag = who, TAGS[chatType]
	if chatType == "CHANNEL" and type(channelName) == "string" and not IsSecret(channelName) and channelName ~= "" then
		tag = channelName:gsub(" %- .*", "") -- "Trade - City": Trade
		heading = who .. " in " .. tag
	elseif HOW[chatType] then
		heading = who .. " " .. HOW[chatType]
	end
	local what = {
		who = who,
		heading = heading,
		tag = tag,
		message = plain,
		color = ChatColor(chatType, type(channelNumber) == "number" and channelNumber or nil),
		npcID = NpcID(guid),
	}
	-- The picture: an NPC's face; a player's class; else what kind of chat.
	local class = not what.npcID and PlayerClass(guid)
	if class and type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[class] then
		what.icon, what.iconCoords = CLASS_ICONS, CLASS_ICON_TCOORDS[class]
		local color = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[class]
		what.whoColor = color and { color.r, color.g, color.b }
	elseif chatType:find("WHISPER") then
		what.icon = WHISPER_ICON
	elseif chatType == "SYSTEM" then
		what.icon = SYSTEM_ICON
	end
	return what
end

-- NPCs who have spoken near you (for From's suggestions), remembered while Notifications is on.
local RememberSpeaker, Speakers = notify.Memory("notifySeenSpeakers", 200)
local speakerWatcher = CreateFrame("Frame")
speakerWatcher:SetScript("OnEvent", function(_, _, _, sender)
	if type(sender) == "string" and not IsSecret(sender) then
		RememberSpeaker((sender:gsub("%-", " ")))
	end
end)
notify.OnToggled(function(on)
	for _, event in ipairs({ "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_MONSTER_WHISPER" }) do
		if on then
			speakerWatcher:RegisterEvent(event)
		else
			speakerWatcher:UnregisterEvent(event)
		end
	end
end)

-- Suggestions for From: your target, NPCs who spoke near you, your friends.
local function SuggestFrom(query)
	local target = {}
	local name = UnitExists("target") and UnitName("target")
	if type(name) == "string" and not IsSecret(name) then
		local _, surname = UnitName("target")
		if type(surname) == "string" and not IsSecret(surname) and surname ~= "" then
			name = name .. " " .. surname
		end
		table.insert(target, { name = name })
	end
	local friends = {}
	if type(C_FriendList) == "table" and C_FriendList.GetNumFriends then
		for index = 1, C_FriendList.GetNumFriends() do
			local info = C_FriendList.GetFriendInfoByIndex(index)
			if info and type(info.name) == "string" then
				table.insert(friends, { name = (info.name:gsub("%-", " ")) })
			end
		end
	end
	return notify.Suggest(query, {
		{ entries = target, note = "your target" },
		{ entries = notify.Newest(Speakers()), note = "spoke near you" },
		{ entries = friends, note = "friend" },
	})
end

-- The start of a game message up to its "%s", for matching ("You have been outbid on").
local function Before(format, fallback)
	local start = type(format) == "string" and format:match("^(.-)%s*%%s")
	return start ~= nil and start ~= "" and start or fallback
end

-- Ready-made ones for the game's own (System) messages: picking one fills in the form.
local EXAMPLES = {
	{ label = "Auction Sold", text = Before(ERR_AUCTION_SOLD_S, "A buyer has been found for your auction of") },
	{ label = "Outbid", text = Before(ERR_AUCTION_OUTBID_S, "You have been outbid on") },
	{ label = "Friend Online", text = "has come online" },
}
for _, example in ipairs(EXAMPLES) do
	example.channels = { system = true }
end

notify.RegisterType({
	key = "chat",
	name = "Chat Message",
	order = 1,
	tip = "An NPC or player says something, or some words come up in chat (the game's own yellow System lines too).",
	channels = CHANNELS,
	fields = {
		{ key = "from", kind = "text", label = "From", hint = "An NPC or player; empty for anyone", target = true, suggest = SuggestFrom },
		{ key = "text", kind = "text", label = "Contains", hint = "Words in the message; empty for anything" },
		{ key = "examples", kind = "examples", choices = EXAMPLES },
		{ key = "channels", kind = "chips", label = "In", choices = CHANNELS },
	},
	Defaults = function(rule)
		rule.channels = {}
		for _, channel in ipairs(CHANNELS) do
			rule.channels[channel.key] = true
		end
	end,
	Validate = function(rule)
		if not next(rule.channels or {}) then
			return "Pick at least one kind of chat."
		end
	end,
	Events = function(rule)
		Upgrade(rule)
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
	Sentence = function(rule)
		Upgrade(rule)
		local places, all = {}, true
		for _, channel in ipairs(CHANNELS) do
			if rule.channels and rule.channels[channel.key] then
				table.insert(places, notify.Gold(channel.phrase))
			else
				all = false
			end
		end
		local who = rule.from and notify.Gold(rule.from) or "anyone"
		local says = rule.text and ("says \"" .. notify.Gold(rule.text) .. "\"") or "says anything"
		return string.format("%s %s in %s", who, says, all and notify.Gold("any chat") or notify.Join(places))
	end,
	Icon = function(rule)
		local only
		for key in pairs(rule.channels or {}) do
			only = only == nil and key or false
		end
		return only == "whisper" and WHISPER_ICON or only == "system" and SYSTEM_ICON or "Interface\\ChatFrame\\UI-ChatConversationIcon"
	end,
	Mood = function()
		return "neutral"
	end,
	Sample = function(rule)
		local npc = rule.channels and rule.channels.npc
		return { who = rule.from or "Someone", tag = npc and "NPC · Say" or "Whisper", message = rule.text or "Hello there!",
			color = npc and { 1, 1, 0.62 } or { 1, 0.5, 1 }, icon = not npc and WHISPER_ICON or nil }
	end,
	Describe = function(rule)
		Upgrade(rule)
		local text
		if rule.from and rule.text then
			text = string.format("%s says \"%s\"", rule.from, rule.text)
		elseif rule.from then
			text = rule.from .. " says anything"
		elseif rule.text then
			text = string.format("Anyone says \"%s\"", rule.text)
		else
			text = "Any message"
		end
		return text, ChannelList(rule)
	end,
})
