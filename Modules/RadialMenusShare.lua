local _, ns = ...

-- Radial Menus in chat: Share in Chat (the ring editor) puts "[NraKit ring: Name]" in your chat
-- box. For others with Radial Menus on, the text becomes a link; clicking it asks your client
-- for the ring over hidden addon whispers, and a window shows it (the ring itself, what each slice
-- does, macro text in full) with Add Ring and Cancel. The rings inside it come along; your key
-- and who gets the ring stay yours.
--
-- As Player Notes does it (PlayerNotesShare.lua): what goes in chat is plain text, each client
-- makes the link; only rings you linked this session are sent, while you're online; the ring
-- goes as one text cut into numbered pieces (addon messages can arrive out of order).
--
-- Messages (prefix NraKitRing, whispers, fields split by tabs):
--   REQ <id> <name>            send me the ring you linked called <name>
--   DENY <id>                  not linked by me (or gone)
--   PART <id> <i> <n> <data>   piece i of n
-- The ring: lines, fields split by tabs (escaped inside fields). The first ring is the one
-- shared; the others are rings inside it (a "ring" slice's id is its place in this list):
--   R <name> <quick slice> <fills itself: "questItems", or empty>
--   S <kind> <id> <name> <text> <label> <icon> <show: group=value,...> <OPie condition>

local UI = ns.UI
local radial = ns.radial

local PREFIX = "NraKitRing"
local LINK_TEXT = "[NraKit ring: %s]"
local LINK_PATTERN = "%[NraKit ring: ([^%]]+)%]"
local LINK_COLOR = "ffffaa33"
local PIECE_BYTES = 220 -- an addon message holds 255
local MAX_RINGS = 8 -- the ring and the rings inside it
local TIMEOUT = 10
local SEND_GAP = 0.1
local RESULT_THROTTLED, RESULT_OFFLINE = 3, 12 -- Enum.SendAddonMessageResult
local WIDTH, HEIGHT = 480, 470
local PAD = UI.PAD
local KINDS_WITH_ID = { spell = true, item = true, mount = true, toy = true, marker = true, ring = true }

local CHAT_EVENTS = {
	"CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
	"CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
	"CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL", "CHAT_MSG_INSTANCE_CHAT",
	"CHAT_MSG_INSTANCE_CHAT_LEADER",
}

local share = {}
ns.radialShare = share

local linked = {} -- [lower-case name] = ring id: rings you linked this session
local requests = {} -- [id] = { from, name, parts = {}, count, heard }
local nextRequest = 1
local queue = {} -- { message, target }
local sending = false
local frame, view -- the review window
local shown -- the shared rings in the review window: { rings = { ... }, from }

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function Enabled()
	return ns:IsModuleEnabled("radialMenus")
end

-- Names compared without case, "First-Surname" as "First Surname".
local function Key(name)
	return (tostring(name or ""):lower():gsub("%-", " "))
end

local function IsMe(name)
	return Key(name) == Key(ns:PlayerName())
end

------------------------------------------------------------------------------
-- The ring as text
------------------------------------------------------------------------------

local ESCAPES = { ["\\"] = "\\\\", ["\t"] = "\\t", ["\n"] = "\\n", ["|"] = "\\p" }
local UNESCAPES = { ["\\"] = "\\", t = "\t", n = "\n", p = "|" }

local function Escape(text)
	return (tostring(text or ""):gsub("[\\\t\n|]", ESCAPES))
end

local function Unescape(text)
	return ((text or ""):gsub("\\(.)", UNESCAPES))
end

local function Optional(text)
	text = Unescape(text)
	return text ~= "" and text or nil
end

-- The ring and every ring inside it (and inside those), at most MAX_RINGS.
local function Bundle(ring)
	local rings, place = { ring }, { [ring.id] = 1 }
	local index = 1
	while rings[index] do
		for _, slice in ipairs(rings[index].slices) do
			local inner = slice.kind == "ring" and radial.Find(slice.id)
			if inner and not place[inner.id] and #rings < MAX_RINGS then
				table.insert(rings, inner)
				place[inner.id] = #rings
			end
		end
		index = index + 1
	end
	return rings, place
end

function share.Encode(ring)
	local rings, place = Bundle(ring)
	local lines = {}
	for _, each in ipairs(rings) do
		table.insert(lines, table.concat({ "R", Escape(each.name), each.quick or "", each.auto or "" }, "\t"))
		-- A ring that fills itself fills itself again for whoever adds it.
		for _, slice in ipairs(each.auto and {} or each.slices) do
			local id = slice.id
			if slice.kind == "ring" then
				id = place[slice.id]
			end
			local show = {}
			for key, value in pairs(type(slice.show) == "table" and slice.show or {}) do
				table.insert(show, key .. "=" .. value)
			end
			table.sort(show)
			if slice.kind ~= "ring" or id then
				table.insert(lines, table.concat({ "S", slice.kind, Escape(id), Escape(slice.name), Escape(slice.text),
					Escape(slice.label), Escape(slice.icon), Escape(table.concat(show, ",")), Escape(slice.showText) }, "\t"))
			end
		end
	end
	return table.concat(lines, "\n")
end

-- Back to { { name, quick, slices }, ... } (the first is the shared ring), or nil. Only what a
-- ring can hold: known kinds, at most MAX_SLICES slices and MAX_RINGS rings.
function share.Decode(text)
	local rings, ring = {}, nil
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local fields = { strsplit("\t", line) }
		if fields[1] == "R" and #rings < MAX_RINGS then
			ring = { name = Optional(fields[2]) or "Shared Ring", quick = tonumber(fields[3]), slices = {},
				auto = radial.AUTO[fields[4] or ""] and fields[4] or nil }
			table.insert(rings, ring)
		elseif fields[1] == "S" and ring and #ring.slices < radial.MAX_SLICES and radial.KINDS[fields[2]] then
			local slice = { kind = fields[2], name = Optional(fields[4]), text = Optional(fields[5]),
				label = Optional(fields[6]), icon = Optional(fields[7]), showText = Optional(fields[9]) }
			local id = Unescape(fields[3])
			slice.id = tonumber(id) or (id ~= "" and id or nil)
			slice.icon = tonumber(slice.icon) or slice.icon
			for pair in (Unescape(fields[8])):gmatch("[^,]+") do
				local key, value = pair:match("^(%w+)=(%w+)$")
				if key then
					slice.show = slice.show or {}
					slice.show[key] = value
				end
			end
			local ok = not KINDS_WITH_ID[slice.kind] or slice.id ~= nil
			if slice.kind == "macro" then
				ok = slice.name ~= nil
			elseif slice.kind == "macrotext" then
				ok = slice.text ~= nil
			elseif slice.kind == "nrakit" then
				ok = type(slice.id) == "string"
			end
			if ok then
				table.insert(ring.slices, slice)
			end
		end
	end
	if not rings[1] then
		return nil
	end
	-- Rings inside: only ones that came along.
	for _, each in ipairs(rings) do
		for index = #each.slices, 1, -1 do
			local slice = each.slices[index]
			if slice.kind == "ring" and not rings[slice.id] then
				table.remove(each.slices, index)
			end
		end
		if each.quick and not each.slices[each.quick] then
			each.quick = nil
		end
	end
	return rings
end

-- Cuts text into pieces of at most PIECE_BYTES, never inside a UTF-8 character.
function share.Cut(text)
	local pieces, start = {}, 1
	while start <= #text do
		local stop = math.min(start + PIECE_BYTES - 1, #text)
		while stop < #text and stop > start do
			local nextByte = text:byte(stop + 1)
			if nextByte < 0x80 or nextByte >= 0xC0 then
				break
			end
			stop = stop - 1
		end
		table.insert(pieces, text:sub(start, stop))
		start = stop + 1
	end
	return pieces
end

-- Adds shared rings as yours: the first is the one returned. A name you have already gets a
-- number ("Mage Port 2").
function share.Add(rings)
	local taken = {}
	for _, ring in ipairs(radial.Rings()) do
		taken[ring.name] = true
	end
	local made = {}
	for index, ring in ipairs(rings) do
		local name, number = ring.name, 2
		while taken[name] do
			name = ring.name .. " " .. number
			number = number + 1
		end
		taken[name] = true
		made[index] = radial.NewRing(name)
	end
	for index, ring in ipairs(rings) do
		local ours = made[index]
		for _, slice in ipairs(ring.slices) do
			local copy = {}
			for key, value in pairs(slice) do
				copy[key] = value
			end
			if copy.kind == "ring" then
				copy.id = made[slice.id].id
			end
			table.insert(ours.slices, copy)
		end
		ours.quick = ring.quick
		ours.auto = ring.auto
	end
	radial.FillAuto()
	radial.Changed()
	return made[1]
end

------------------------------------------------------------------------------
-- Sending
------------------------------------------------------------------------------

local Pump
Pump = function()
	local item = queue[1]
	if not item then
		sending = false
		return
	end
	local result = C_ChatInfo.SendAddonMessage(PREFIX, item.message, "WHISPER", item.target)
	if result == RESULT_THROTTLED then
		C_Timer.After(1, Pump)
		return
	end
	table.remove(queue, 1)
	C_Timer.After(SEND_GAP, Pump)
end

local function Queue(message, target)
	table.insert(queue, { message = message, target = target })
	if not sending then
		sending = true
		Pump()
	end
end

-- Puts "[NraKit ring: Name]" in your chat box, and lets the ring be fetched.
function share.Link(ring)
	linked[ring.name:lower()] = ring.id
	local text = LINK_TEXT:format(ring.name)
	if not ChatFrameUtil.InsertLink(text) then
		ChatFrameUtil.OpenChat(text)
	end
end

local function Answer(id, name, sender)
	local ring = Enabled() and radial.Find(linked[name:lower()] or 0)
	if not ring then
		Queue("DENY\t" .. id, sender)
		return
	end
	local pieces = share.Cut(share.Encode(ring))
	for index, piece in ipairs(pieces) do
		Queue(table.concat({ "PART", id, index, #pieces, piece }, "\t"), sender)
	end
	ns:Debug("rings", "Sent ring %s to %s in %d pieces", ring.name, sender, #pieces)
end

------------------------------------------------------------------------------
-- Fetching
------------------------------------------------------------------------------

local ShowReview

local function CheckTimeout(id)
	local request = requests[id]
	if request and GetTime() - request.heard >= TIMEOUT - 0.01 then
		requests[id] = nil
		ns:Print(("No answer from %s about the ring %s. They may be offline, or not have NraKit with Radial Menus on.")
			:format(request.from, request.name))
	end
end

-- Asks whoever linked it for the ring.
function share.Request(from, name)
	if IsMe(from) then
		ns:OpenRings(true)
		return
	end
	if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
		ns:Print("Rings can't be fetched right now (combat or an instance). Try again in a moment.")
		return
	end
	local id = tostring(nextRequest)
	nextRequest = nextRequest + 1
	local result = C_ChatInfo.SendAddonMessage(PREFIX, table.concat({ "REQ", id, name }, "\t"), "WHISPER", from)
	if result == RESULT_OFFLINE then
		ns:Print(from .. " is offline: ask them to link the ring again when they're on.")
		return
	end
	requests[id] = { from = from, name = name, parts = {}, heard = GetTime() }
	ns:Print(("Asking %s for their ring %s..."):format(from, name))
	C_Timer.After(TIMEOUT, function()
		CheckTimeout(id)
	end)
end

local function OnPiece(id, index, count, data, sender)
	local request = requests[id]
	if not request or Key(sender) ~= Key(request.from) then
		return
	end
	index, count = tonumber(index), tonumber(count)
	if not index or not count or index < 1 or index > count then
		return
	end
	request.parts[index] = data
	request.count = count
	request.heard = GetTime()
	C_Timer.After(TIMEOUT, function()
		CheckTimeout(id)
	end)
	for part = 1, count do
		if not request.parts[part] then
			return
		end
	end
	requests[id] = nil
	local rings = share.Decode(table.concat(request.parts, "", 1, count))
	if rings then
		ShowReview({ rings = rings, from = request.from })
	end
end

function share.OnMessage(text, sender)
	if not Enabled() or IsSecret(text) or IsSecret(sender) then
		return
	end
	local kind, id, a, b, c = strsplit("\t", text, 5)
	if kind == "REQ" and a then
		Answer(id, a, sender)
	elseif kind == "PART" then
		OnPiece(id, a, b, c or "", sender)
	elseif kind == "DENY" and requests[id] then
		local request = requests[id]
		requests[id] = nil
		ns:Print(("%s hasn't linked a ring called %s since they logged in. Ask them to link it again.")
			:format(request.from, request.name))
	end
end

------------------------------------------------------------------------------
-- Chat links
------------------------------------------------------------------------------

local function Filter(_, event, message, author, ...)
	if not Enabled() or IsSecret(message) or IsSecret(author) or type(message) ~= "string" then
		return false
	end
	if not message:find("[NraKit ring: ", 1, true) then
		return false
	end
	-- A whisper you send shows the receiver as its author.
	local owner = event == "CHAT_MSG_WHISPER_INFORM" and ns:PlayerName() or author
	if not owner or owner:find(":", 1, true) then
		return false
	end
	local linkedText = message:gsub(LINK_PATTERN, function(name)
		return ("|c%s|Haddon:nrakit:ring:%s:%s|h[NraKit ring: %s]|h|r"):format(LINK_COLOR, owner, name, name)
	end)
	return false, linkedText, author, ...
end

local function OnLinkClicked(_, link)
	if type(link) ~= "string" then
		return
	end
	local from, name = link:match("^addon:nrakit:ring:([^:]+):(.+)$")
	if from and Enabled() then
		share.Request(from, name)
	end
end

------------------------------------------------------------------------------
-- Review window: the ring, what each slice does, Add Ring.
------------------------------------------------------------------------------

local function Describe(rings, slice)
	if slice.kind == "ring" then
		local inner = rings[slice.id]
		return inner and inner.name or "?", "Ring (comes along)"
	end
	local info = radial.KINDS[slice.kind]
	local name = radial.Describe(slice)
	if slice.kind == "macrotext" then
		return slice.label or "Macro Text", "Macro Text: " .. slice.text
	end
	return name, info and info.label or ""
end

local function Render()
	local rings = shown.rings
	local main = rings[1]
	frame.name:SetText(main.name)
	frame.from:SetText(("Shared by %s"):format(shown.from))
	-- The preview reads ring slices from your rings: show the shared ones by name instead.
	local preview = { name = main.name, quick = main.quick, slices = {} }
	for _, slice in ipairs(main.slices) do
		if slice.kind == "ring" then
			local inner = rings[slice.id]
			local first = inner and inner.slices[1]
			local icon
			if first and first.kind ~= "ring" then
				icon = select(2, radial.Describe(first))
			end
			table.insert(preview.slices, { kind = "macrotext", label = inner and inner.name or "?", icon = icon })
		else
			table.insert(preview.slices, slice)
		end
	end
	view:SetRing(preview)
	view:SetScale(math.min(1, 200 / radial.ViewSize(#preview.slices)))
	local lines, macro = {}, false
	for index, each in ipairs(rings) do
		if index > 1 then
			table.insert(lines, "")
			table.insert(lines, ("|cffffd100Inside it: %s|r"):format(each.name))
		end
		if each.auto then
			table.insert(lines, "|cff999999Fills itself with the quest items in your bags you can use.|r")
		end
		for _, slice in ipairs(each.slices) do
			local name, what = Describe(rings, slice)
			table.insert(lines, ("%s  |cff999999%s|r"):format(name, what))
			macro = macro or slice.kind == "macrotext" or slice.kind == "macro"
		end
	end
	frame.list:SetText(table.concat(lines, "\n"))
	frame.warning:SetShown(macro)
	frame.add.text:SetText(#rings > 1 and ("Add %d Rings"):format(#rings) or "Add Ring")
	frame.add:SetWidth(frame.add.text:GetStringWidth() + 24)
end

local function CreateReviewWindow()
	frame = UI.CreateWindow("NraKitRingShareFrame", "Shared Ring", WIDTH, HEIGHT, 0)
	local body = frame.body
	frame.name = body:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	frame.name:SetPoint("TOPLEFT", PAD + 2, -PAD)
	frame.name:SetTextColor(unpack(UI.GOLD))
	frame.from = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	frame.from:SetPoint("TOPLEFT", frame.name, "BOTTOMLEFT", 0, -4)
	local holder = CreateFrame("Frame", nil, body)
	holder:SetPoint("TOPLEFT", 0, -PAD - 40)
	holder:SetPoint("RIGHT")
	holder:SetHeight(200)
	view = radial.CreateRingView(holder)
	view:SetPoint("CENTER")
	local scroll = UI.CreateScrollArea(body)
	scroll:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", PAD, -8)
	scroll:SetPoint("BOTTOMRIGHT", -PAD - 14, 64)
	scroll.content:SetWidth(WIDTH - 2 * PAD - 14)
	frame.list = scroll.content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.list:SetPoint("TOPLEFT")
	frame.list:SetWidth(WIDTH - 2 * PAD - 14)
	frame.list:SetJustifyH("LEFT")
	frame.list:SetSpacing(3)
	scroll.content:SetHeight(400)
	frame.warning = body:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	frame.warning:SetPoint("BOTTOMLEFT", PAD + 2, 44)
	frame.warning:SetPoint("RIGHT", -PAD, 0)
	frame.warning:SetJustifyH("LEFT")
	frame.warning:SetTextColor(1, 0.6, 0.2)
	frame.warning:SetText("It has macros: read what they do before you use them.")

	local footer = CreateFrame("Frame", nil, body)
	footer:SetPoint("BOTTOMLEFT")
	footer:SetPoint("BOTTOMRIGHT")
	footer:SetHeight(34)
	UI.AddLine(footer, "TOP")
	frame.add = UI.CreateFlatButton(footer, "Add Ring", 22)
	frame.add:SetPoint("RIGHT", -PAD, 0)
	frame.add:SetSelected(true)
	frame.add:SetScript("OnClick", function()
		local ring = share.Add(shown.rings)
		frame:Hide()
		ns:Print(("Added the ring %s. Give it a key in /nra rings to use it."):format(ring.name))
		ns:OpenRings(true)
	end)
	frame.cancel = UI.CreateFlatButton(footer, "Cancel", 22)
	frame.cancel:SetPoint("RIGHT", frame.add, "LEFT", -6, 0)
	frame.cancel:SetScript("OnClick", function()
		frame:Hide()
	end)
end

ShowReview = function(shared)
	if not frame then
		CreateReviewWindow()
	end
	shown = shared
	frame:Show()
	Render()
end
share.ShowReview = ShowReview

------------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------------

for _, event in ipairs(CHAT_EVENTS) do
	ChatFrameUtil.AddMessageEventFilter(event, Filter)
end
EventRegistry:RegisterCallback("SetItemRef", OnLinkClicked, share)

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("CHAT_MSG_ADDON")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "CHAT_MSG_ADDON" then
		local prefix, text, _, sender = ...
		if prefix == PREFIX then
			share.OnMessage(text, sender)
		end
	else
		C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	end
end)
