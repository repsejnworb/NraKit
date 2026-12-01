local _, ns = ...

-- Toasts: NraKit's messages on screen, one look for every feature, in two styles (Alerts'
-- option): Cards (the default; see "Cards" below) or the Original floating text described here.
-- Every spec works in both; the card-only fields (mood, celebrate, eyebrow...) are ignored here.
--
-- ns.toast.Show{
--   style = "big" | "small",  big: a heading, a large line with an icon and a detail line, with a
--                             pop (Farm Goals' "Goal complete"); small: quieter and lower (a
--                             milestone, "3 quests to turn in here")
--   heading, text, detail,    the lines (each optional: without a heading the text is at the top,
--                             without text the list follows the heading)
--   textFont = font object,   for the text, e.g. "GameFontNormalHuge" (a zone's name)
--   lines = { "..." or { text, onClick, header, icon / atlas, iconColor }, ... },
--                             a list under it: one group, centred under the text, as wide as its
--                             longest line but no wider than the text above it (long lines wrap),
--                             the lines left-aligned in it. A header line (small capitals, an icon
--                             before it) starts a section; the lines under it line up with its
--                             title. A line with onClick opens what it's about (clicking elsewhere
--                             does the message's onClick). The message grows to fit.
--   icon = texture / atlas =, shown left of the text (optional)
--   headingColor = { r, g, b },
--   duration = seconds,       before it fades (default 6 big, 3 small); the mouse on it keeps it up
--   size = scale,             (default 1)
--   onClick = function,       makes it clickable (it closes when clicked); otherwise clicks go through
--   skipIfBusy = true,        drop it instead of waiting when the screen is full of toasts
--   key = "...",              one of its kind: while a toast with this key is up (or waiting),
--                             this one isn't shown; the one up stays a while longer instead
-- }
-- Toasts stack, up to MAX_SHOWN at once: the newest pops up at the top, always the same place,
-- and pushes the older ones down (they slide). More wait their turn (a big one first in line);
-- when one goes, the older ones below it slide up into the gap.

local UI = ns.UI
local toast = {}
ns.toast = toast

local FADE = 1
local HOVER_GRACE = 2 -- seconds a toast stays after the mouse leaves it
local LIST_MIN_WIDTH = 220 -- a list may be this wide even under a short title
local LIST_INSET = 20 -- where a section's title and its lines start, after the icon
local MAX_SHOWN = 3 -- at once; more wait their turn
local MAX_QUEUE = 5 -- waiting; more are dropped
local TOP = 260 -- the newest toast's top edge, above the middle of the screen
local GAP = 8
local SLIDE = 12 -- how quickly toasts slide down into a gap
local DEFAULTS = { big = { duration = 6 }, small = { duration = 3 } }

local free = { big = {}, small = {} } -- toast frames not in use
local shown = {} -- on screen, oldest first (the newest is at the top)
local queue = {}
local ShowNext, ShowLines

-- Big: overshoots and settles; small: a gentle pop.
local function PopScale(style, age)
	if style == "small" then
		return age < 0.2 and (1.12 - 0.12 * age / 0.2) or 1
	end
	if age < 0.18 then
		return 1.35 - 0.4 * (age / 0.18)
	elseif age < 0.35 then
		return 0.95 + 0.05 * ((age - 0.18) / 0.17)
	end
	return 1
end

local function Place(frame)
	frame:ClearAllPoints()
	frame:SetPoint("TOP", UIParent, "CENTER", 0, frame.y)
end

-- Where each toast belongs: the newest at the top, the older ones below it. A new one goes
-- straight to its place (and pops); the others slide there (OnUpdate).
local function Restack()
	local y = TOP
	for index = #shown, 1, -1 do
		local frame = shown[index]
		frame.targetY = y
		if not frame.y then
			frame.y = y
			Place(frame)
		end
		y = y - frame:GetHeight() - GAP
	end
end

local function OnUpdate(self, elapsed)
	if self.y and self.targetY and self.y ~= self.targetY then
		local step = (self.targetY - self.y) * math.min(1, (elapsed or 0) * SLIDE)
		self.y = math.abs(self.targetY - self.y) < 0.5 and self.targetY or self.y + step
		Place(self)
	end
	local now = GetTime()
	if self:IsMouseOver() and now - self.shownAt > 0.35 then
		self.holdUntil = math.max(self.holdUntil, now + HOVER_GRACE) -- the mouse on it keeps it up
	end
	self.inner:SetScale(PopScale(self.style, now - self.shownAt) * self.size)
	if now > self.holdUntil + FADE then
		self:Hide()
	elseif now > self.holdUntil then
		self:SetAlpha(1 - (now - self.holdUntil) / FADE)
	else
		self:SetAlpha(1)
	end
end

local function CreateToastFrame(style)
	local big = style == "big"
	local width, height = big and 640 or 520, big and 110 or 64
	-- The holder stays put; the inner frame is scaled around its centre for the pop.
	local frame = CreateFrame("Frame", nil, UIParent)
	frame:SetSize(width, height)
	frame.baseHeight = height -- placed in the stack by Restack
	frame.maxWidth = width -- it's as wide as what it shows, up to this
	frame:SetFrameStrata("HIGH")
	frame:Hide()
	frame.style = style
	local inner = CreateFrame("Frame", nil, frame)
	inner:SetSize(width, height)
	inner:SetPoint("CENTER")
	frame.inner = inner

	frame.heading = inner:CreateFontString(nil, "OVERLAY", big and "GameFontNormalLarge" or "GameFontNormalSmall")
	frame.text = inner:CreateFontString(nil, "OVERLAY", big and "GameFontNormalHuge" or "GameFontNormalLarge")
	frame.text:SetTextColor(1, 1, 1)
	frame.detail = inner:CreateFontString(nil, "OVERLAY", big and "GameFontHighlight" or "GameFontHighlightSmall")
	frame.detail:SetTextColor(unpack(UI.TEXT))
	frame.detail:SetWidth(width - 40)
	frame.detail:SetWordWrap(false)
	frame.lines = {} -- the list's lines (buttons, made as needed)
	frame.icon = inner:CreateTexture(nil, "ARTWORK")
	local iconSize = big and 44 or 20
	frame.icon:SetSize(iconSize, iconSize)
	frame.iconSize = iconSize

	frame.heading:SetPoint("TOP", 0, 0)
	frame:SetScript("OnUpdate", OnUpdate)
	frame:SetScript("OnMouseUp", function(self)
		local onClick = self.onClick
		self:Hide()
		if onClick then
			onClick()
		end
	end)
	frame:HookScript("OnHide", function(self)
		for index, each in ipairs(shown) do
			if each == self then
				table.remove(shown, index)
			end
		end
		self.y, self.targetY = nil, nil
		table.insert(free[self.style], self)
		Restack()
		ShowNext()
	end)
	return frame
end

local function LineButton(frame, index)
	local line = frame.lines[index]
	if not line then
		line = CreateFrame("Button", nil, frame.inner)
		line.icon = line:CreateTexture(nil, "ARTWORK")
		line.icon:SetSize(14, 14)
		line.icon:SetPoint("TOPLEFT", 0, 0)
		line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		line.text:SetPoint("TOPLEFT")
		line.text:SetJustifyH("LEFT")
		line.text:SetWordWrap(true)
		line.highlight = line:CreateTexture(nil, "HIGHLIGHT")
		line.highlight:SetAllPoints()
		line.highlight:SetColorTexture(1, 1, 1, 0.08)
		line:SetScript("OnClick", function(self)
			local onClick = self.onClick
			frame:Hide()
			if onClick then
				onClick()
			end
		end)
		frame.lines[index] = line
	end
	return line
end

-- Lays out the list under `above`: a centred block as wide as its longest line. Returns its height.
function ShowLines(frame, lines, above)
	for _, line in ipairs(frame.lines) do
		line:Hide()
	end
	if #lines == 0 then
		return 0, 0
	end
	-- Headers: small capitals after their icon; the lines under them line up with the title.
	local width = 0
	for index, entry in ipairs(lines) do
		local line = LineButton(frame, index)
		entry = type(entry) == "table" and entry or { text = entry }
		local header = entry.header == true
		line.inset = LIST_INSET
		line.text:SetFontObject(header and "GameFontNormalSmall" or "GameFontHighlightSmall")
		line.text:ClearAllPoints()
		line.text:SetPoint("TOPLEFT", line.inset, header and -1 or 0)
		line.text:SetWidth(0)
		line.text:SetText(entry.text)
		if entry.atlas then
			line.icon:SetAtlas(entry.atlas)
			line.icon:SetTexCoord(0, 1, 0, 1)
		elseif entry.icon then
			line.icon:SetTexture(entry.icon)
			line.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		line.icon:SetVertexColor(unpack(entry.iconColor or { 1, 1, 1 }))
		line.icon:SetShown(header and (entry.atlas or entry.icon) ~= nil)
		width = math.max(width, line.text:GetStringWidth() + line.inset)
	end
	-- No wider than the line above it: the group sits under the title, long lines wrap.
	local limit = math.max(above:GetStringWidth() + LIST_INSET, LIST_MIN_WIDTH)
	width = math.min(math.ceil(width) + 2, limit)
	local height, previous = 0, nil
	for index, entry in ipairs(lines) do
		local line = frame.lines[index]
		local header = type(entry) == "table" and entry.header == true
		line.text:SetWidth(width - line.inset)
		local lineHeight = math.max(line.text:GetStringHeight(), header and 14 or 0)
		line:SetSize(width, lineHeight)
		line:ClearAllPoints()
		local gap = header and index > 1 and 8 or 2 -- a little room above each section
		if previous then
			line:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
		else
			line:SetPoint("TOP", above, "BOTTOM", 0, -8)
		end
		line.onClick = type(entry) == "table" and entry.onClick or nil
		line:EnableMouse(line.onClick ~= nil)
		line:Show()
		height = height + lineHeight + gap
		previous = line
	end
	return height + 10, width
end

local function Display(spec)
	local style = spec.style == "big" and "big" or "small"
	local frame = table.remove(free[style]) or CreateToastFrame(style)
	frame.heading:SetText(spec.heading or "")
	frame.heading:SetTextColor(unpack(spec.headingColor or UI.ACCENT))
	frame.text:SetFontObject(spec.textFont or (style == "big" and "GameFontNormalHuge" or "GameFontNormalLarge"))
	frame.text:SetText(spec.text or "")
	frame.detail:SetText(spec.detail or "")
	frame.detail:SetShown(spec.detail ~= nil)

	-- Icon left of the text, both centred together.
	local hasIcon = spec.icon ~= nil or spec.atlas ~= nil
	if spec.atlas then
		frame.icon:SetAtlas(spec.atlas)
		frame.icon:SetTexCoord(0, 1, 0, 1)
	elseif spec.icon then
		frame.icon:SetTexture(spec.icon)
		frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	frame.icon:SetShown(hasIcon)
	local shift = hasIcon and (frame.iconSize + 8) / 2 or 0
	frame.text:ClearAllPoints()
	if spec.heading then
		frame.text:SetPoint("TOP", frame.heading, "BOTTOM", shift, style == "big" and -8 or -4)
	else
		frame.text:SetPoint("TOP", frame.inner, "TOP", shift, 0) -- the text is the headline
	end
	frame.icon:ClearAllPoints()
	frame.icon:SetPoint("RIGHT", frame.text, "LEFT", -8, 0)
	frame.detail:ClearAllPoints()
	frame.detail:SetPoint("TOP", frame.text, "BOTTOM", -shift, style == "big" and -8 or -4)

	-- The list, under the detail, the text or (with neither) the heading.
	local hasText = spec.text ~= nil and spec.text ~= ""
	frame.text:SetShown(hasText)
	frame.icon:SetShown(hasIcon and hasText)
	local above = spec.detail and frame.detail or hasText and frame.text or frame.heading
	local listHeight, listWidth = ShowLines(frame, spec.lines or {}, above)
	local height = (hasText and frame.baseHeight or 24) + listHeight
	frame:SetHeight(height)
	frame.inner:SetHeight(height)

	-- As wide as its widest line, and a little more (the mouse area: hover and clicks).
	local widest = math.max(frame.heading:GetStringWidth(), listWidth)
	if hasText then
		widest = math.max(widest, frame.text:GetStringWidth() + (hasIcon and frame.iconSize + 8 or 0))
	end
	if spec.detail then
		widest = math.max(widest, frame.detail:GetStringWidth())
	end
	local width = math.min(math.ceil(widest) + 32, frame.maxWidth)
	frame:SetWidth(width)
	frame.inner:SetWidth(width)

	frame.key = spec.key
	frame.onClick = spec.onClick
	frame:EnableMouse(spec.onClick ~= nil)
	frame.size = spec.size or 1
	frame.shownAt = GetTime()
	frame.holdUntil = frame.shownAt + (spec.duration or DEFAULTS[style].duration)
	frame:SetAlpha(1)
	table.insert(shown, frame)
	Restack()
	frame:Show()
end

function ShowNext()
	while #shown < MAX_SHOWN and #queue > 0 do
		Display(table.remove(queue, 1))
	end
end

-- The Original look (floating text).
local function LegacyShow(spec)
	if spec.key then
		for _, frame in ipairs(shown) do
			if frame.key == spec.key then
				-- Already up: it stays as if it had just come.
				frame.holdUntil = math.max(frame.holdUntil, GetTime() + (spec.duration or DEFAULTS[frame.style].duration))
				return
			end
		end
		for _, waiting in ipairs(queue) do
			if waiting.key == spec.key then
				return
			end
		end
	end
	if #shown < MAX_SHOWN then
		Display(spec)
	elseif not spec.skipIfBusy and #queue < MAX_QUEUE then
		-- A big one (a goal done) is first in line.
		table.insert(queue, spec.style == "big" and 1 or #queue + 1, spec)
	end
end

------------------------------------------------------------------------------
-- Cards: the Alerts look (the default). Every message is a card in one stack at the top of the
-- screen (Alerts' Move puts it elsewhere): a translucent dark panel with a soft shadow, a bar
-- and a faint wash of its mood's colour down the left, a picture, a small-caps eyebrow line,
-- a title, a body, optional lines (a list) and meters, the player's note, and a line along the
-- bottom running down as its time does. The mouse on it keeps it up; right-click (or its x,
-- shown on hover) dismisses it; a left click does its onClick, if it has one. A celebration
-- (a goal done) gets a shine across it.
--
-- Its spec is toast.Show's, plus: card = true (always a card, even in the Original look),
-- mood = "neutral" | "good" | "warning", celebrate, eyebrow (else heading), title (else text),
-- body (else detail), tag (small, top right), npcID (a talking 3D portrait), iconCoords,
-- titleColor, note, sections = { { title, icon/atlas, iconColor, names, more, onClick }, ... }
-- (side by side, each clickable: the zone arrival's quests and to-dos; the card widens for two),
-- meters = { { label, fraction, text, color? }, ... }, countdown =
-- { endsAt = GetTime(), label } (the title counts down: "Battle Shout: 9s left").
------------------------------------------------------------------------------

local CARD_WIDTH = 400
local WIDE_CARD = 480 -- with two sections side by side
local COLUMN_GAP = 16
local PICTURE = 52
local CARD_PAD = 12
local CARD_GAP = 6
local SHADOW = 8 -- how far a card's shadow fades out
local CARD_QUEUE = 5
local SLIDE_IN = 0.25
local CARD_FADE = 0.6
local CARD_HOVER_GRACE = 1.5
local SHINE_TIME = 0.9
local MAX_METERS = 3
local MAX_LINES = 12
local RAN_OUT_FOR = 2 -- seconds "ran out" shows, when a countdown ends while the card is up
local TALK_ANIMATION = 60 -- a portrait's talking animation
local REMOVE_ICON = "Interface\\Buttons\\UI-StopButton"
local MOODS = {
	neutral = UI.ACCENT,
	good = { 0.3, 0.85, 0.35 },
	warning = { 1, 0.3, 0.25 },
}
toast.MOODS = MOODS

local cardAnchor -- the stack hangs under it; Alerts' Move drags it
local freeCards, cards, cardQueue = {}, {}, {}
local ShowNextCard

-- The Alerts settings (with defaults while they aren't saved yet).
local function Setting(key, default)
	local value = NraKitDB and NraKitDB[key]
	if value == nil then
		return default
	end
	return value
end

function toast.Style()
	return Setting("alertsStyle", "cards")
end

function toast.DefaultDuration()
	return Setting("alertsDuration", 8)
end

local function CardScale()
	return Setting("alertsScale", 100) / 100
end

local function Opacity()
	return Setting("alertsOpacity", 85) / 100
end

local function MaxCards()
	return Setting("alertsMax", 3)
end

function toast.Anchor()
	if not cardAnchor then
		cardAnchor = CreateFrame("Frame", "NraKitAlertsAnchor", UIParent)
		cardAnchor:SetSize(CARD_WIDTH, 1)
		cardAnchor:SetFrameStrata("HIGH")
		cardAnchor:SetMovable(true)
		cardAnchor:SetClampedToScreen(true)
		toast.PlaceAnchor()
	end
	return cardAnchor
end

-- Where the stack is: saved by Move, else the top middle of the screen.
function toast.PlaceAnchor()
	local anchor = toast.Anchor()
	local position = NraKitDB and (NraKitDB.alertsPosition or NraKitDB.notifyCardPosition)
	anchor:ClearAllPoints()
	if position then
		anchor:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	else
		anchor:SetPoint("TOP", UIParent, "TOP", 0, -120)
	end
end

-- Where each card belongs: the oldest at the top, the newer ones under it. Other frames can
-- join the stack (the reminders card: toast.Dock); they go first.
local docked = {}
local function StackFrames()
	local list = {}
	for _, frame in ipairs(docked) do
		if frame:IsShown() then
			table.insert(list, frame)
		end
	end
	for _, frame in ipairs(cards) do
		table.insert(list, frame)
	end
	return list
end

local function PlaceCard(frame)
	local scale = frame:GetScale()
	frame:ClearAllPoints()
	frame:SetPoint("TOP", toast.Anchor(), "TOP", 0, ((frame.targetY or 0) + (frame.slide or 0)) / scale)
end

local function RestackCards()
	local y = 0
	for _, frame in ipairs(StackFrames()) do
		frame.targetY = y
		if frame.docked then
			PlaceCard(frame)
		end
		y = y - frame:GetHeight() * frame:GetScale() - CARD_GAP
	end
end

-- A docked frame changed height (the reminders card's list): the cards under it move.
toast.Restack = RestackCards

-- A frame of a feature's own (the reminders card) joins the stack while it's shown; it uses
-- toast.Skin for the look.
function toast.Dock(frame)
	for _, each in ipairs(docked) do
		if each == frame then
			RestackCards()
			return
		end
	end
	frame.docked = true
	table.insert(docked, frame)
	frame:HookScript("OnHide", function()
		RestackCards()
	end)
	frame:HookScript("OnShow", function(self)
		self:SetScale(CardScale())
		self.SetOpacity()
		RestackCards()
	end)
	RestackCards()
end

local function Clock(seconds)
	seconds = math.ceil(seconds)
	if seconds >= 60 then
		return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
	end
	return seconds .. "s"
end

local function CountdownTitle(countdown)
	local left = countdown.endsAt - GetTime()
	if left <= 0 then
		return countdown.label .. " ran out"
	end
	return countdown.label .. ": " .. Clock(left) .. " left"
end

-- The look every card (and a docked frame) shares: shadow, translucent background, mood bar
-- and wash. frame.SetMood(mood) recolours it; frame.SetOpacity() follows the setting.
function toast.Skin(frame)
	-- A soft shadow: each side fades out from the card's edge (not a flat rim: that reads as a
	-- grey frame over a bright scene).
	frame.shadows = {}
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
		local vertical = side == "TOP" or side == "BOTTOM"
		if vertical then
			shadow:SetPoint(side == "TOP" and "BOTTOMLEFT" or "TOPLEFT", frame, side .. "LEFT", 0, 0)
			shadow:SetPoint(side == "TOP" and "BOTTOMRIGHT" or "TOPRIGHT", frame, side .. "RIGHT", 0, 0)
			shadow:SetHeight(SHADOW)
		else
			shadow:SetPoint(side == "LEFT" and "TOPRIGHT" or "TOPLEFT", frame, "TOP" .. side, 0, 0)
			shadow:SetPoint(side == "LEFT" and "BOTTOMRIGHT" or "BOTTOMLEFT", frame, "BOTTOM" .. side, 0, 0)
			shadow:SetWidth(SHADOW)
		end
		shadow:SetColorTexture(0, 0, 0, 0.2)
		if shadow.SetGradient and CreateColor then
			local dark, clear = CreateColor(0, 0, 0, 0.4), CreateColor(0, 0, 0, 0)
			-- The gradient's first colour is at the bottom (vertical) or left (horizontal).
			if side == "TOP" then
				shadow:SetGradient("VERTICAL", dark, clear)
			elseif side == "BOTTOM" then
				shadow:SetGradient("VERTICAL", clear, dark)
			elseif side == "LEFT" then
				shadow:SetGradient("HORIZONTAL", clear, dark)
			else
				shadow:SetGradient("HORIZONTAL", dark, clear)
			end
		end
		table.insert(frame.shadows, shadow)
	end
	frame.skinBg = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
	frame.skinBg:SetAllPoints()
	frame.skinWash = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
	frame.skinWash:SetPoint("TOPLEFT")
	frame.skinWash:SetPoint("BOTTOMLEFT")
	frame.skinWash:SetWidth(180)
	UI.AddBorder(frame)
	frame.skinBar = frame:CreateTexture(nil, "ARTWORK")
	frame.skinBar:SetPoint("TOPLEFT", 1, -1)
	frame.skinBar:SetPoint("BOTTOMLEFT", 1, 1)
	frame.skinBar:SetWidth(3)
	function frame.SetOpacity()
		local alpha = Opacity()
		-- Lighter at the top, a little darker at the bottom.
		frame.skinBg:SetColorTexture(0.05, 0.05, 0.07, alpha)
		if frame.skinBg.SetGradient and CreateColor then
			frame.skinBg:SetGradient("VERTICAL", CreateColor(0.03, 0.03, 0.05, alpha), CreateColor(0.09, 0.09, 0.12, alpha))
		end
		for _, shadow in ipairs(frame.shadows) do
			shadow:SetAlpha(alpha)
		end
	end
	function frame.SetMood(mood)
		local color = MOODS[mood] or MOODS.neutral
		frame.moodColor = color
		frame.skinBar:SetColorTexture(color[1], color[2], color[3], 1)
		frame.skinWash:SetColorTexture(color[1], color[2], color[3], 0.12)
		if frame.skinWash.SetGradient and CreateColor then
			frame.skinWash:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], 0.14), CreateColor(color[1], color[2], color[3], 0))
		end
	end
	frame.SetOpacity()
	frame.SetMood("neutral")
end

local function CardOnUpdate(self, elapsed)
	self.age = self.age + elapsed
	local hovered = self:IsMouseOver()
	-- Hovered: stays (and its time line stays full) until a little after the mouse leaves.
	if hovered then
		self.endsAt = math.max(self.endsAt, self.age + CARD_HOVER_GRACE)
	end
	self.close:SetAlpha(hovered and 0.9 or 0)
	-- Fully there for its whole time (the line along the bottom running down), then it fades.
	local left = self.endsAt - self.age
	if left <= -CARD_FADE then
		self:Hide()
		return
	end
	local slideIn = math.min(self.age / SLIDE_IN, 1)
	self.slide = 14 * (1 - slideIn)
	self:SetAlpha(math.min(slideIn, left < 0 and 1 + left / CARD_FADE or 1))
	PlaceCard(self)
	self.timer:SetWidth(math.max((self:GetWidth() - 2) * math.min(math.max(left, 0) / self.duration, 1), 0.01))
	if self.countdown then
		local title = CountdownTitle(self.countdown)
		if title ~= self.title:GetText() then
			self.title:SetText(title)
		end
	end
	-- A celebration: a shine sweeps across once.
	if self.celebrate and self.age < SHINE_TIME then
		self.shine:Show()
		self.shine:SetPoint("LEFT", self, "LEFT", (self:GetWidth() + 120) * (self.age / SHINE_TIME) - 120, 0)
	else
		self.shine:Hide()
	end
	-- A portrait that loaded covers the icon under it, and talks.
	if self.model:IsShown() and not self.modelReady then
		local fileID = self.model:GetModelFileID()
		if fileID and fileID ~= 0 then
			self.modelReady = true
			self.icon:Hide()
			self.model:SetAnimation(TALK_ANIMATION)
		end
	end
end

-- A card frame. inPanel: drawn inside a settings panel (the live preview), not in the stack.
local function CreateCard(inPanel)
	local frame = CreateFrame("Frame", nil, inPanel or UIParent)
	frame:SetSize(CARD_WIDTH, 80)
	frame:SetFrameStrata(inPanel and inPanel:GetFrameStrata() or "HIGH")
	frame:Hide()
	frame:EnableMouse(not inPanel)
	toast.Skin(frame)
	frame:SetScript("OnMouseUp", function(self, button)
		local onClick = self.onClick
		if button == "RightButton" then
			self:Hide()
		elseif onClick then
			self:Hide()
			onClick()
		end
	end)

	-- The picture: a framed square with the icon, and a portrait over it.
	local slot = CreateFrame("Frame", nil, frame)
	slot:SetSize(PICTURE, PICTURE)
	slot:SetPoint("TOPLEFT", CARD_PAD + 3, -CARD_PAD)
	local slotBg = slot:CreateTexture(nil, "BACKGROUND")
	slotBg:SetAllPoints()
	slotBg:SetColorTexture(0, 0, 0, 0.35)
	UI.AddBorder(slot)
	frame.icon = slot:CreateTexture(nil, "ARTWORK")
	frame.icon:SetPoint("TOPLEFT", 1, -1)
	frame.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	frame.model = CreateFrame("PlayerModel", nil, slot)
	frame.model:SetPoint("TOPLEFT", 1, -1)
	frame.model:SetPoint("BOTTOMRIGHT", -1, 1)
	frame.slot = slot

	-- A thin x at the top right, shown while the mouse is on the card.
	frame.close = CreateFrame("Button", nil, frame)
	frame.close:SetSize(16, 16)
	frame.close:SetPoint("TOPRIGHT", -6, -6)
	local x = frame.close:CreateTexture(nil, "ARTWORK")
	x:SetSize(9, 9)
	x:SetPoint("CENTER")
	x:SetTexture(REMOVE_ICON)
	x:SetVertexColor(0.8, 0.8, 0.8)
	frame.close:SetScript("OnClick", function()
		frame:Hide()
	end)
	frame.close:SetAlpha(0)

	frame.tag = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	frame.tag:SetPoint("TOPRIGHT", -26, -CARD_PAD - 1)
	frame.tag:SetJustifyH("RIGHT")
	frame.eyebrow = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	frame.eyebrow:SetJustifyH("LEFT")
	frame.eyebrow:SetWordWrap(false)
	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	frame.title:SetJustifyH("LEFT")
	frame.title:SetWordWrap(false)
	frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	frame.body:SetJustifyH("LEFT")
	frame.body:SetSpacing(2)
	frame.body:SetMaxLines(3)
	frame.body:SetTextColor(0.86, 0.86, 0.86)
	frame.note = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.note:SetJustifyH("LEFT")
	frame.note:SetTextColor(unpack(UI.TEXT_DIM))
	frame.note:SetMaxLines(2)
	frame.rows, frame.meters, frame.columns = {}, {}, {}

	-- The time left: a line along the bottom, running down.
	frame.timer = frame:CreateTexture(nil, "OVERLAY")
	frame.timer:SetPoint("BOTTOMLEFT", 1, 1)
	frame.timer:SetHeight(2)

	-- A celebration's shine.
	frame.shine = frame:CreateTexture(nil, "OVERLAY")
	frame.shine:SetSize(120, 200)
	frame.shine:SetColorTexture(1, 1, 1, 0.1)
	if frame.shine.SetGradient and CreateColor then
		frame.shine:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.16))
	end
	frame.shine:SetBlendMode("ADD")
	frame.shine:Hide()

	if inPanel then
		return frame
	end
	frame:SetScript("OnUpdate", CardOnUpdate)
	frame:HookScript("OnHide", function(self)
		for index, each in ipairs(cards) do
			if each == self then
				table.remove(cards, index)
			end
		end
		self.model:ClearModel()
		table.insert(freeCards, self)
		RestackCards()
		ShowNextCard()
	end)
	return frame
end

-- A list line: a section's header (small capitals after its icon) or a line under it.
local function Row(frame, index)
	local row = frame.rows[index]
	if not row then
		row = CreateFrame("Frame", nil, frame)
		row:SetHeight(16)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(14, 14)
		row.icon:SetPoint("LEFT")
		row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.text:SetPoint("LEFT", 18, 0)
		row.text:SetPoint("RIGHT")
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(false)
		frame.rows[index] = row
	end
	return row
end

-- Each line hangs under the one before it (the first under `above`, which starts where the text
-- does), so they all line up with the title.
local function ShowRows(frame, lines, above)
	for _, row in ipairs(frame.rows) do
		row:Hide()
	end
	local height, previous = 0, above
	for index = 1, math.min(#lines, MAX_LINES) do
		local entry = type(lines[index]) == "table" and lines[index] or { text = lines[index] }
		local row = Row(frame, index)
		local header = entry.header == true
		row.text:SetFontObject(header and "GameFontNormalSmall" or "GameFontHighlightSmall")
		row.text:SetText(entry.text or "")
		if entry.atlas then
			row.icon:SetAtlas(entry.atlas)
		elseif entry.icon then
			row.icon:SetTexture(entry.icon)
		end
		row.icon:SetVertexColor(unpack(entry.iconColor or { 1, 1, 1 }))
		row.icon:SetShown(header and (entry.atlas or entry.icon) ~= nil)
		row:ClearAllPoints()
		local gap = index == 1 and 8 or (header and 8 or 1)
		row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
		row:SetPoint("RIGHT", frame, "RIGHT", -CARD_PAD, 0)
		row:Show()
		height = height + 16 + gap
		previous = row
	end
	return height, previous
end

-- A section (a column): its header and its lines; clicking it opens what it's about.
local function Column(frame, index)
	local column = frame.columns[index]
	if not column then
		column = CreateFrame("Button", nil, frame)
		local highlight = column:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetPoint("TOPLEFT", -4, 2)
		highlight:SetPoint("BOTTOMRIGHT", 4, -2)
		highlight:SetColorTexture(1, 1, 1, 0.05)
		column.rows = {}
		column:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		column:SetScript("OnClick", function(self, button)
			frame:Hide()
			if button ~= "RightButton" and self.onClick then
				self.onClick()
			end
		end)
		frame.columns[index] = column
	end
	return column
end

local function ColumnRow(column, index)
	local row = column.rows[index]
	if not row then
		row = column:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row:SetJustifyH("LEFT")
		row:SetWordWrap(false) -- a long name ends in "..." inside its column
		column.rows[index] = row
	end
	return row
end

-- The sections side by side under `above`, from `left`, `width` wide in all. Returns their height.
local function ShowColumns(frame, sections, above, left, width)
	for _, column in ipairs(frame.columns) do
		column:Hide()
	end
	if #sections == 0 then
		return 0
	end
	local count = math.min(#sections, 2)
	local columnWidth = (width - COLUMN_GAP * (count - 1)) / count
	local tallest = 0
	for index = 1, count do
		local section, column = sections[index], Column(frame, index)
		column.onClick = section.onClick
		for _, row in ipairs(column.rows) do
			row:Hide()
		end
		if not column.icon then
			column.icon = column:CreateTexture(nil, "ARTWORK")
			column.icon:SetSize(14, 14)
			column.icon:SetPoint("TOPLEFT")
			column.header = column:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
			column.header:SetPoint("TOPLEFT", 18, -1)
			column.header:SetPoint("RIGHT")
			column.header:SetJustifyH("LEFT")
			column.header:SetWordWrap(false)
		end
		if section.atlas then
			column.icon:SetAtlas(section.atlas)
		else
			column.icon:SetTexture(section.icon)
		end
		column.icon:SetVertexColor(unpack(section.iconColor or { 1, 1, 1 }))
		column.icon:SetShown(section.atlas ~= nil or section.icon ~= nil)
		column.header:SetText(section.title or "")
		local y, lines = -18, {}
		for _, name in ipairs(section.names or {}) do
			table.insert(lines, name)
		end
		if section.more then
			table.insert(lines, section.more)
		end
		for line, text in ipairs(lines) do
			local row = ColumnRow(column, line)
			row:SetText(text)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 18, y)
			row:SetPoint("RIGHT")
			row:SetTextColor(unpack(line == #lines and section.more and UI.TEXT_DIM or { 0.9, 0.9, 0.9 }))
			row:Show()
			y = y - 16
		end
		column:ClearAllPoints()
		column:SetPoint("TOPLEFT", above, "BOTTOMLEFT", (index - 1) * (columnWidth + COLUMN_GAP), -10)
		column:SetSize(columnWidth, -y)
		column:Show()
		tallest = math.max(tallest, -y)
	end
	return tallest + 10
end

-- A meter: label, bar, value.
local function Meter(frame, index)
	local meter = frame.meters[index]
	if not meter then
		meter = CreateFrame("Frame", nil, frame)
		meter:SetHeight(16)
		meter.label = meter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		meter.label:SetPoint("LEFT")
		meter.label:SetWidth(110)
		meter.label:SetJustifyH("LEFT")
		meter.label:SetWordWrap(false)
		meter.value = meter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		meter.value:SetPoint("RIGHT")
		meter.value:SetWidth(54)
		meter.value:SetJustifyH("RIGHT")
		local track = meter:CreateTexture(nil, "BACKGROUND")
		track:SetPoint("LEFT", 114, 0)
		track:SetPoint("RIGHT", -58, 0)
		track:SetHeight(6)
		track:SetColorTexture(1, 1, 1, 0.08)
		meter.track = track
		meter.fill = meter:CreateTexture(nil, "ARTWORK")
		meter.fill:SetPoint("LEFT", track, "LEFT")
		meter.fill:SetHeight(6)
		frame.meters[index] = meter
	end
	return meter
end

local function ShowMeters(frame, meters, above, textWidth)
	for _, meter in ipairs(frame.meters) do
		meter:Hide()
	end
	local height, previous = 0, above
	for index = 1, math.min(#meters, MAX_METERS) do
		local spec, meter = meters[index], Meter(frame, index)
		meter:ClearAllPoints()
		meter:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, index == 1 and -6 or -2)
		meter:SetPoint("RIGHT", frame, "RIGHT", -CARD_PAD, 0)
		meter.label:SetText(spec.label or "")
		meter.value:SetText(spec.text or "")
		local color = spec.color or UI.ACCENT
		meter.fill:SetColorTexture(color[1], color[2], color[3], 0.9)
		local width = textWidth - 114 - 58
		meter.fill:SetWidth(math.max(width * math.min(math.max(spec.fraction or 0, 0), 1), 0.01))
		meter:Show()
		height = height + 16 + (index == 1 and 6 or 2)
		previous = meter
	end
	return height
end

-- Fills a card with spec's content and lays it out (its height); the look follows the Alerts
-- settings. Shared by the stack and the settings' live preview.
local function FillCard(frame, spec)
	local cardWidth = spec.sections and #spec.sections > 1 and WIDE_CARD or CARD_WIDTH
	frame:SetWidth(cardWidth)
	frame:SetScale(CardScale() * (spec.size or 1))
	frame.SetOpacity()
	frame.SetMood(spec.mood)
	local mood = frame.moodColor

	-- The picture, if there's anything to show; the text starts after it (or at the edge).
	local hasPicture = spec.icon ~= nil or spec.atlas ~= nil or spec.npcID ~= nil
	frame.slot:SetShown(hasPicture)
	frame.icon:Show()
	if spec.atlas then
		frame.icon:SetAtlas(spec.atlas)
		frame.icon:SetTexCoord(0, 1, 0, 1)
	else
		frame.icon:SetTexture(spec.icon or "Interface\\ChatFrame\\UI-ChatConversationIcon")
		frame.icon:SetTexCoord(unpack(spec.iconCoords or { 0.08, 0.92, 0.08, 0.92 }))
	end
	frame.modelReady = false
	if spec.npcID then
		frame.model:Show()
		frame.model:SetCreature(spec.npcID)
		frame.model:SetPortraitZoom(1)
	else
		frame.model:Hide()
	end
	local left = hasPicture and (CARD_PAD + 3 + PICTURE + 12) or (CARD_PAD + 10)
	local textWidth = cardWidth - left - CARD_PAD

	frame.tag:SetText(spec.tag or "")
	local eyebrow = spec.eyebrow or spec.heading
	frame.eyebrow:SetShown(eyebrow ~= nil)
	frame.eyebrow:SetText(eyebrow and eyebrow:upper() or "")
	frame.eyebrow:SetTextColor(mood[1], mood[2], mood[3])
	frame.eyebrow:ClearAllPoints()
	frame.eyebrow:SetPoint("TOPLEFT", left, -CARD_PAD + 1)
	frame.eyebrow:SetPoint("RIGHT", frame.tag, "LEFT", -8, 0)

	frame.countdown = spec.countdown
	frame.title:SetText(spec.countdown and CountdownTitle(spec.countdown) or spec.title or spec.text or "")
	frame.title:SetTextColor(unpack(spec.titleColor or { 1, 1, 1 }))
	frame.title:ClearAllPoints()
	if eyebrow then
		frame.title:SetPoint("TOPLEFT", frame.eyebrow, "BOTTOMLEFT", 0, -4)
	else
		frame.title:SetPoint("TOPLEFT", left, -CARD_PAD)
	end
	frame.title:SetPoint("RIGHT", eyebrow and frame or frame.tag, eyebrow and "RIGHT" or "LEFT", eyebrow and -CARD_PAD or -8, 0)

	local body = spec.body or spec.detail
	frame.body:SetShown(body ~= nil)
	frame.body:SetText(body or "")
	frame.body:ClearAllPoints()
	frame.body:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -5)
	frame.body:SetPoint("RIGHT", -CARD_PAD, 0)
	local last = body and frame.body or frame.title

	local linesHeight
	if spec.sections then
		ShowRows(frame, {}, last)
		linesHeight = ShowColumns(frame, spec.sections, last, left, textWidth)
		-- What comes next goes under the tallest column (they start level with the title).
		if linesHeight > 0 then
			last = frame.columns[1]
			for _, column in ipairs(frame.columns) do
				if column:IsShown() and column:GetHeight() > last:GetHeight() then
					last = column
				end
			end
		end
	else
		for _, column in ipairs(frame.columns) do
			column:Hide()
		end
		linesHeight, last = ShowRows(frame, spec.lines or {}, last)
	end

	frame.note:ClearAllPoints()
	frame.note:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -5)
	frame.note:SetPoint("RIGHT", -CARD_PAD, 0)
	frame.note:SetText(spec.note or "")
	frame.note:SetShown(spec.note ~= nil)
	if spec.note then
		last = frame.note
	end

	-- As tall as its text, list and meters, and at least as tall as its picture.
	local textHeight = (eyebrow and frame.eyebrow:GetStringHeight() + 4 or 0) + frame.title:GetStringHeight()
		+ (body and 5 + frame.body:GetStringHeight() or 0)
		+ linesHeight
		+ (spec.note and 5 + frame.note:GetStringHeight() or 0)
		+ ShowMeters(frame, spec.meters or {}, last, textWidth)
	frame:SetHeight(math.max(hasPicture and (PICTURE + 2 * CARD_PAD) or 0, textHeight + 2 * CARD_PAD + 2))

	frame.timer:SetColorTexture(mood[1], mood[2], mood[3], 0.7)
end

-- While a preview is up (Preview Alerts), cards show in front of NraKit's windows.
local frontUntil = 0
function toast.InFrontFor(seconds)
	frontUntil = GetTime() + seconds
end

local function DisplayCard(spec)
	local frame = table.remove(freeCards) or CreateCard()
	frame:SetFrameStrata(GetTime() < frontUntil and "FULLSCREEN_DIALOG" or "HIGH")
	FillCard(frame, spec)
	frame.duration = spec.duration or toast.DefaultDuration()
	if spec.countdown then
		-- Not past running out (and saying so for a moment).
		frame.duration = math.min(frame.duration, math.max(spec.countdown.endsAt - GetTime(), 0) + RAN_OUT_FOR)
	end
	frame.key, frame.onClick, frame.celebrate = spec.key, spec.onClick, spec.celebrate
	frame.age, frame.endsAt, frame.slide = 0, frame.duration, 14
	frame:SetAlpha(0)
	table.insert(cards, frame)
	RestackCards()
	PlaceCard(frame)
	frame:Show()
end

function ShowNextCard()
	while #cards < MaxCards() and #cardQueue > 0 do
		DisplayCard(table.remove(cardQueue, 1))
	end
end

local function ShowCard(spec)
	if spec.key then
		for _, frame in ipairs(cards) do
			if frame.key == spec.key then
				-- Already up: it stays as if it had just come.
				frame.endsAt = math.max(frame.endsAt, frame.age + (spec.duration or frame.duration))
				return
			end
		end
		for _, waiting in ipairs(cardQueue) do
			if waiting.key == spec.key then
				return
			end
		end
	end
	if #cards < MaxCards() then
		DisplayCard(spec)
	elseif not spec.skipIfBusy and #cardQueue < CARD_QUEUE then
		-- A celebration (a goal done) is first in line.
		table.insert(cardQueue, spec.celebrate and 1 or #cardQueue + 1, spec)
	end
end

-- The cards showing (for tests and features that want to know).
function toast.Cards()
	return cards
end

-- Hides every card, and the ones waiting their turn.
function toast.ClearCards()
	wipe(cardQueue)
	while #cards > 0 do
		cards[1]:Hide()
	end
end

-- Shows a message: a card (Alerts' look, the default) or Original floating text.
function toast.Show(spec)
	if spec.card or toast.Style() ~= "original" then
		ShowCard(spec)
	else
		LegacyShow(spec)
	end
end

-- Whether a message (of this Original style, or any) is showing now.
function toast.IsShowing(style)
	if not style and #cards > 0 then
		return true
	end
	for _, frame in ipairs(shown) do
		if not style or frame.style == style then
			return true
		end
	end
	return false
end

------------------------------------------------------------------------------
-- The live preview (in Alerts' settings): one card over a bright bit of "world", in the look
-- picked, redrawn as the settings change; its time line runs down at the time picked, again
-- and again.
------------------------------------------------------------------------------

local PREVIEW_HEIGHT = 140
local CHECKERBOARD = "colorpicker-checkerboard" -- the game's colour picker's, behind its opacity
local PREVIEW_SAMPLE = { eyebrow = "Goal complete", text = "4,000 Silk Cloth", detail = "in 1h 15m  ·  worth 84g",
	icon = 132905, mood = "good" }
local previews = {} -- every live preview made (redrawn together)

local function PreviewOnUpdate(self, elapsed)
	local duration = toast.DefaultDuration()
	self.age = ((self.age or 0) + elapsed) % (duration + CARD_FADE)
	local left = duration - self.age
	self:SetAlpha(left < 0 and 1 + left / CARD_FADE or 1)
	self.timer:SetWidth(math.max((self:GetWidth() - 2) * math.max(left, 0) / duration, 0.01))
end

function toast.CreatePreview(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetHeight(PREVIEW_HEIGHT)
	-- A checkerboard, like the game's colour picker behind its opacity: the usual way to show how
	-- see-through something is. Tiled at its own size (stretched, its squares would distort),
	-- the last ones cut to fit; laid out on Refresh, when the panel's width is known.
	local plain = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
	plain:SetAllPoints()
	plain:SetColorTexture(0.75, 0.75, 0.75, 1) -- under the tiles (and if the atlas is ever missing)
	panel.tiles = {}
	UI.AddBorder(panel)
	panel.card = CreateCard(panel)
	panel.card:SetScript("OnUpdate", PreviewOnUpdate)
	-- The Original look: floating text.
	panel.heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	panel.heading:SetPoint("TOP", 0, -34)
	panel.heading:SetTextColor(0.3, 0.85, 0.35)
	panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	panel.text:SetPoint("TOP", panel.heading, "BOTTOM", 0, -6)
	panel.text:SetTextColor(1, 1, 1)
	panel.detail = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	panel.detail:SetPoint("TOP", panel.text, "BOTTOM", 0, -6)

	-- The checkerboard's tiles, across the panel's width.
	local function Tile()
		local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(CHECKERBOARD)
		local tileWidth, tileHeight = info and info.width or 0, info and info.height or 0
		if tileWidth <= 0 or tileHeight <= 0 then
			return
		end
		local columns = math.ceil(math.max(panel:GetWidth(), 1) / tileWidth)
		local rows = math.ceil(PREVIEW_HEIGHT / tileHeight)
		local index = 0
		for row = 0, rows - 1 do
			for column = 0, columns - 1 do
				index = index + 1
				local tile = panel.tiles[index]
				if not tile then
					tile = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
					tile:SetAtlas(CHECKERBOARD)
					panel.tiles[index] = tile
				end
				-- The last column and row are cut to fit inside the panel.
				local width = math.min(tileWidth, panel:GetWidth() - column * tileWidth)
				local height = math.min(tileHeight, PREVIEW_HEIGHT - row * tileHeight)
				tile:SetSize(width, height)
				local left, right = info.leftTexCoord or 0, info.rightTexCoord or 1
				local top, bottom = info.topTexCoord or 0, info.bottomTexCoord or 1
				tile:SetTexCoord(left, left + (right - left) * width / tileWidth, top, top + (bottom - top) * height / tileHeight)
				tile:ClearAllPoints()
				tile:SetPoint("TOPLEFT", column * tileWidth, -row * tileHeight)
				tile:Show()
			end
		end
		for extra = index + 1, #panel.tiles do
			panel.tiles[extra]:Hide()
		end
	end

	function panel:Refresh()
		Tile()
		local original = toast.Style() == "original"
		self.card:SetShown(not original)
		self.heading:SetShown(original)
		self.text:SetShown(original)
		self.detail:SetShown(original)
		if original then
			self.heading:SetText(PREVIEW_SAMPLE.eyebrow:upper())
			self.text:SetText(PREVIEW_SAMPLE.text)
			self.detail:SetText(PREVIEW_SAMPLE.detail)
			return
		end
		FillCard(self.card, PREVIEW_SAMPLE)
		-- Its size, as far as it fits in the panel.
		local width = math.max(self:GetWidth(), 200)
		local scale = math.min(CardScale(), (width - 24) / CARD_WIDTH, (PREVIEW_HEIGHT - 16) / self.card:GetHeight())
		self.card:SetScale(scale)
		self.card:ClearAllPoints()
		self.card:SetPoint("CENTER", self, "CENTER", 0, 0)
		self.card:Show()
	end
	table.insert(previews, panel)
	return panel
end

-- An Alerts setting changed: the live previews show it.
function toast.RefreshPreviews()
	for _, panel in ipairs(previews) do
		if panel:IsShown() then
			panel:Refresh()
		end
	end
end

------------------------------------------------------------------------------
-- Moving the stack
------------------------------------------------------------------------------

local mover

local function SavePosition()
	local point, _, relativePoint, x, y = toast.Anchor():GetPoint()
	NraKitDB.alertsPosition = { point, relativePoint, x, y }
	NraKitDB.notifyCardPosition = nil
end

local function CreateMover()
	mover = CreateFrame("Frame", nil, toast.Anchor())
	mover:SetSize(CARD_WIDTH, 80)
	mover:SetPoint("TOP")
	mover:SetFrameStrata("DIALOG")
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetScript("OnDragStart", function()
		toast.Anchor():StartMoving()
	end)
	mover:SetScript("OnDragStop", function()
		toast.Anchor():StopMovingOrSizing()
		SavePosition()
	end)
	local bg = mover:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
	UI.AddBorder(mover)
	local text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOP", 0, -16)
	text:SetText("NraKit's alerts appear here. Drag to move.")
	local done = UI.CreateFlatButton(mover, "Done", 22)
	done:SetWidth(80)
	done:SetSelected(true)
	done:SetPoint("BOTTOMRIGHT", -10, 10)
	done:SetScript("OnClick", function()
		mover:Hide()
		local onDone = mover.onDone
		mover.onDone = nil
		if onDone then
			onDone()
		end
	end)
	local reset = UI.CreateFlatButton(mover, "Reset Position", 22)
	reset:SetWidth(reset.text:GetStringWidth() + 22)
	reset:SetPoint("RIGHT", done, "LEFT", -6, 0)
	reset:SetScript("OnClick", function()
		NraKitDB.alertsPosition, NraKitDB.notifyCardPosition = nil, nil
		toast.PlaceAnchor()
	end)
end

-- Shows where the cards go, to drag somewhere else (Done hides it again, then onDone).
function toast.Move(onDone)
	if not mover then
		CreateMover()
	end
	mover.onDone = onDone
	mover:Show()
end

------------------------------------------------------------------------------
-- Arrival: one small message when you enter a zone, with what features have for you there
-- (quests to turn in, to-dos). Features add their part as they notice; parts within a moment
-- of each other share one message. Dropped in combat (stale by the end of the fight).
--
-- ns.arrival.Add{ zone = "Ironforge", title = "|cff..QUESTS (2)|r", icon = file / atlas = name,
--   iconColor = { r, g, b }?, names = { ... }, onClick = function,
--   order = number (lower first; quests 1, reminders and to-dos 2) }
-- Shown as the zone's name (large), then the sections as one group centred under it: each its
-- title in small capitals after its icon, and its names under the title, one per line.
------------------------------------------------------------------------------

local arrival = {}
ns.arrival = arrival
local ARRIVAL_CAP = 6 -- names per part (a part can ask for more: to-dos all show); the rest counted
local ARRIVAL_SECONDS_PER_LINE = 0.5
local ARRIVAL_MAX_SECONDS = 15
local pending = {}

function arrival.Flush()
	local parts = pending
	pending = {}
	if #parts == 0 or InCombatLockdown() then
		return
	end
	table.sort(parts, function(a, b)
		return (a.order or 9) < (b.order or 9)
	end)
	local zones, seen, lines, sections, clicks = {}, {}, {}, {}, {}
	for _, part in ipairs(parts) do
		if part.zone and not seen[part.zone] then
			seen[part.zone] = true
			table.insert(zones, part.zone)
		end
		-- Its names, up to its cap; exactly one over shows that one instead of "and 1 more".
		local names, cap = part.names or {}, part.cap or ARRIVAL_CAP
		if #names == cap + 1 then
			cap = cap + 1
		end
		local shownNames, more = {}, nil
		for index, name in ipairs(names) do
			if index > cap then
				more = string.format("and %d more: click to see them all", #names - cap)
				break
			end
			table.insert(shownNames, name)
		end
		-- Original: one list; Cards: a column each.
		table.insert(lines, { text = part.title, header = true, icon = part.icon, atlas = part.atlas, iconColor = part.iconColor,
			onClick = part.onClick })
		for _, name in ipairs(shownNames) do
			table.insert(lines, { text = name, onClick = part.onClick })
		end
		if more then
			table.insert(lines, { text = "|cff999999" .. more .. "|r", onClick = part.onClick })
		end
		table.insert(sections, { title = part.title, icon = part.icon, atlas = part.atlas, iconColor = part.iconColor,
			names = shownNames, more = more, onClick = part.onClick })
		table.insert(clicks, part.onClick)
	end
	toast.Show({
		style = "small",
		eyebrow = "Arrived",
		key = "arrival:" .. table.concat(zones, ","), -- zoning in and out doesn't show it again
		text = table.concat(zones, " · "), -- the headline
		textFont = "GameFontNormalHuge",
		lines = lines,
		sections = sections,
		-- A longer list stays a little longer.
		duration = math.min(toast.DefaultDuration() + #lines * ARRIVAL_SECONDS_PER_LINE, ARRIVAL_MAX_SECONDS),
		-- Clicking the message opens all of it (a section opens just what it's about).
		onClick = function()
			for _, onClick in ipairs(clicks) do
				onClick()
			end
		end,
	})
end

function arrival.Add(part)
	table.insert(pending, part)
	if #pending == 1 then
		C_Timer.After(0.3, arrival.Flush)
	end
end
