local _, ns = ...

-- Notify's alert card: a dark panel at the top of the screen (movable), one per notification
-- that fires. Every trigger type fills the same slots:
--
--   notify.card.Show{
--     mood = "neutral" | "good" | "warning",  the accent bar's colour (orange, green, red)
--     npcID = number,             a 3D portrait of that NPC (talking) in the picture slot
--     icon = texture, iconCoords = { l, r, t, b },  the picture otherwise (or under the
--                                 portrait until it loads, and if it never does)
--     title, titleColor = { r, g, b },   who or what (gold by default)
--     tag,                        where it's from, small at the top right ("NPC · Say", "Trade")
--     body,                       what was said or what happened (up to 3 lines)
--     note,                       the player's own note on the notification
--     meters = { { label, fraction = 0..1, text, color = { r, g, b }? }, ... },  bars (up to 3)
--                                 under it: a value and how far it is ("Free bag slots ■■□ 3")
--     duration = seconds,         (default 10); a line along the bottom runs down with it
--     countdown = { endsAt = GetTime(), label },  the title counts down ("Battle Shout: 9s
--                                 left", then "Battle Shout ran out" for a moment if it runs
--                                 out while the card is up)
--   }
--
-- Cards slide in under each other, up to MAX_SHOWN at once; more wait their turn. The mouse on
-- one keeps it up; right-click it or its X to dismiss it.
-- notify.card.Move() shows where they go, to drag somewhere else (NraKitDB.notifyCardPosition).

local UI = ns.UI
local notify = ns.notify
local card = {}
notify.card = card

local WIDTH = 400
local PICTURE = 56
local PAD = 12
local GAP = 6
local MAX_SHOWN = 3
local MAX_QUEUE = 5
local SLIDE_IN = 0.25
local FADE_OUT = 0.6
local HOVER_GRACE = 1.5 -- seconds a card stays after the mouse leaves it
local DEFAULT_DURATION = 10
local MOODS = {
	neutral = UI.ACCENT,
	good = { 0.3, 0.85, 0.35 },
	warning = { 1, 0.3, 0.25 },
}
local TALK_ANIMATION = 60 -- the model's talking animation
local MAX_METERS = 3
local RAN_OUT_FOR = 2 -- seconds "ran out" shows, when it runs out while the card is up

-- "9s", "1:05".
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
local METER_HEIGHT = 16

local anchor -- the cards hang under it; it's what Move drags
local free, shown, queue = {}, {}, {}
local ShowNext

local function Anchor()
	if not anchor then
		anchor = CreateFrame("Frame", "NraKitNotifyCardAnchor", UIParent)
		anchor:SetSize(WIDTH, 1)
		anchor:SetFrameStrata("HIGH")
		anchor:SetMovable(true)
		anchor:SetClampedToScreen(true)
		local position = NraKitDB.notifyCardPosition
		if position then
			anchor:SetPoint(position[1], UIParent, position[2], position[3], position[4])
		else
			anchor:SetPoint("TOP", UIParent, "TOP", 0, -120)
		end
	end
	return anchor
end

-- Where each card belongs: the oldest at the top, the newer ones under it.
local function Restack()
	local y = 0
	for _, frame in ipairs(shown) do
		frame.targetY = y
		y = y - frame:GetHeight() - GAP
	end
end

local function Place(frame)
	frame:ClearAllPoints()
	frame:SetPoint("TOP", Anchor(), "TOP", 0, frame.targetY + (frame.slide or 0))
end

local function OnUpdate(self, elapsed)
	self.age = self.age + elapsed
	-- Hovered: stays (and its time line stays full) until a little after the mouse leaves.
	if self:IsMouseOver() then
		self.endsAt = math.max(self.endsAt, self.age + HOVER_GRACE)
	end
	local left = self.endsAt - self.age
	if left <= 0 then
		self:Hide()
		return
	end
	local slideIn = math.min(self.age / SLIDE_IN, 1)
	self.slide = 14 * (1 - slideIn)
	self:SetAlpha(math.min(slideIn, left / FADE_OUT, 1))
	Place(self)
	self.timer:SetWidth(math.max((self:GetWidth() - 2) * math.min(left / self.duration, 1), 0.01))
	if self.countdown then
		local title = CountdownTitle(self.countdown)
		if title ~= self.title:GetText() then
			self.title:SetText(title)
		end
	end
	-- A portrait that loaded covers the icon under it.
	if self.model:IsShown() and not self.modelReady then
		local fileID = self.model:GetModelFileID()
		if fileID and fileID ~= 0 then
			self.modelReady = true
			self.icon:Hide()
			self.model:SetAnimation(TALK_ANIMATION)
		end
	end
end

local function CreateCard()
	local frame = CreateFrame("Frame", nil, UIParent)
	frame:SetSize(WIDTH, 80)
	frame:SetFrameStrata("HIGH")
	frame:Hide()
	-- The mouse keeps it up; right-click dismisses it.
	frame:EnableMouse(true)
	frame:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" then
			self:Hide()
		end
	end)
	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(unpack(UI.BG))
	UI.AddBorder(frame)

	frame.accent = frame:CreateTexture(nil, "ARTWORK")
	frame.accent:SetPoint("TOPLEFT", 1, -1)
	frame.accent:SetPoint("BOTTOMLEFT", 1, 1)
	frame.accent:SetWidth(3)

	-- The picture: a framed square with the icon, and the portrait over it.
	local slot = CreateFrame("Frame", nil, frame)
	slot:SetSize(PICTURE, PICTURE)
	slot:SetPoint("TOPLEFT", PAD + 3, -PAD + 2)
	local slotBg = slot:CreateTexture(nil, "BACKGROUND")
	slotBg:SetAllPoints()
	slotBg:SetColorTexture(1, 1, 1, 0.05)
	UI.AddBorder(slot)
	frame.icon = slot:CreateTexture(nil, "ARTWORK")
	frame.icon:SetPoint("TOPLEFT", 4, -4)
	frame.icon:SetPoint("BOTTOMRIGHT", -4, 4)
	frame.model = CreateFrame("PlayerModel", nil, slot)
	frame.model:SetPoint("TOPLEFT", 1, -1)
	frame.model:SetPoint("BOTTOMRIGHT", -1, 1)
	frame.slot = slot

	frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonNoScripts")
	frame.close:SetSize(20, 20)
	frame.close:SetPoint("TOPRIGHT", -3, -3)
	frame.close:SetScript("OnClick", function()
		frame:Hide()
	end)
	frame.tag = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	frame.tag:SetPoint("TOPRIGHT", -PAD - 18, -PAD - 1)
	frame.tag:SetJustifyH("RIGHT")
	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	frame.title:SetPoint("TOPLEFT", slot, "TOPRIGHT", 12, -1)
	frame.title:SetPoint("RIGHT", frame.tag, "LEFT", -8, 0)
	frame.title:SetJustifyH("LEFT")
	frame.title:SetWordWrap(false)
	frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	frame.body:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -5)
	frame.body:SetPoint("RIGHT", -PAD, 0)
	frame.body:SetJustifyH("LEFT")
	frame.body:SetSpacing(2)
	frame.body:SetMaxLines(3)
	frame.note = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.note:SetPoint("RIGHT", -PAD, 0)
	frame.note:SetJustifyH("LEFT")
	frame.note:SetTextColor(unpack(UI.TEXT))
	frame.note:SetMaxLines(2)

	frame.meters = {}

	-- The time left: a line along the bottom, running down.
	frame.timer = frame:CreateTexture(nil, "OVERLAY")
	frame.timer:SetPoint("BOTTOMLEFT", 1, 1)
	frame.timer:SetHeight(2)

	frame:SetScript("OnUpdate", OnUpdate)
	frame:HookScript("OnHide", function(self)
		for index, each in ipairs(shown) do
			if each == self then
				table.remove(shown, index)
			end
		end
		self.model:ClearModel()
		table.insert(free, self)
		Restack()
		ShowNext()
	end)
	return frame
end

-- A meter row: label, bar, value text.
local function Meter(frame, index)
	local meter = frame.meters[index]
	if not meter then
		meter = CreateFrame("Frame", nil, frame)
		meter:SetHeight(METER_HEIGHT)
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

-- The meters under `above`; returns how tall they are.
local function ShowMeters(frame, meters, above)
	for _, meter in ipairs(frame.meters) do
		meter:Hide()
	end
	local height, previous = 0, above
	for index = 1, math.min(#meters, MAX_METERS) do
		local spec, meter = meters[index], Meter(frame, index)
		meter:ClearAllPoints()
		meter:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, index == 1 and -6 or -2)
		meter:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
		meter.label:SetText(spec.label or "")
		meter.value:SetText(spec.text or "")
		local color = spec.color or UI.ACCENT
		meter.fill:SetColorTexture(color[1], color[2], color[3], 0.9)
		local width = (WIDTH - 2 * PAD - PICTURE - 15) - 114 - 58
		meter.fill:SetWidth(math.max(width * math.min(math.max(spec.fraction or 0, 0), 1), 0.01))
		meter:Show()
		height = height + METER_HEIGHT + (index == 1 and 6 or 2)
		previous = meter
	end
	return height
end

local function Display(spec)
	local frame = table.remove(free) or CreateCard()
	local mood = MOODS[spec.mood] or MOODS.neutral
	frame.accent:SetColorTexture(mood[1], mood[2], mood[3], 1)
	frame.timer:SetColorTexture(mood[1], mood[2], mood[3], 0.7)

	frame.icon:SetTexture(spec.icon or "Interface\\ChatFrame\\UI-ChatConversationIcon")
	if spec.iconCoords then
		frame.icon:SetTexCoord(unpack(spec.iconCoords))
	else
		frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	frame.icon:Show()
	frame.modelReady = false
	if spec.npcID then
		frame.model:Show()
		frame.model:SetCreature(spec.npcID)
		frame.model:SetPortraitZoom(1)
	else
		frame.model:Hide()
	end

	frame.countdown = spec.countdown
	frame.title:SetText(spec.countdown and CountdownTitle(spec.countdown) or spec.title or "")
	frame.title:SetTextColor(unpack(spec.titleColor or UI.GOLD))
	frame.tag:SetText(spec.tag or "")
	frame.body:SetText(spec.body or "")
	frame.body:SetShown(spec.body ~= nil)
	frame.note:ClearAllPoints()
	frame.note:SetPoint("TOPLEFT", spec.body and frame.body or frame.title, "BOTTOMLEFT", 0, -5)
	frame.note:SetPoint("RIGHT", -PAD, 0)
	frame.note:SetText(spec.note or "")
	frame.note:SetShown(spec.note ~= nil)

	-- As tall as its text and meters, and at least as tall as the picture.
	local last = spec.note and frame.note or spec.body and frame.body or frame.title
	local textHeight = frame.title:GetStringHeight()
		+ (spec.body and 5 + frame.body:GetStringHeight() or 0)
		+ (spec.note and 5 + frame.note:GetStringHeight() or 0)
		+ ShowMeters(frame, spec.meters or {}, last)
	frame:SetHeight(math.max(PICTURE + 2 * PAD - 4, textHeight + 2 * PAD + 2))

	frame.duration = spec.duration or DEFAULT_DURATION
	if spec.countdown then
		-- Not past running out (and saying so for a moment).
		frame.duration = math.min(frame.duration, math.max(spec.countdown.endsAt - GetTime(), 0) + RAN_OUT_FOR)
	end
	frame.age, frame.endsAt, frame.slide = 0, frame.duration, 14
	frame:SetAlpha(0)
	table.insert(shown, frame)
	Restack()
	Place(frame)
	frame:Show()
	ns:Debug("notify", "card: %s (%s), portrait %s", tostring(spec.title), tostring(spec.tag), tostring(spec.npcID))
end

function ShowNext()
	while #shown < MAX_SHOWN and #queue > 0 do
		Display(table.remove(queue, 1))
	end
end

function card.Show(spec)
	if #queue >= MAX_QUEUE then
		return
	end
	table.insert(queue, spec)
	ShowNext()
end

-- The cards showing (for tests).
function card.Shown()
	return shown
end

------------------------------------------------------------------------------
-- Moving
------------------------------------------------------------------------------

local mover

local function SavePosition()
	local point, _, relativePoint, x, y = Anchor():GetPoint()
	NraKitDB.notifyCardPosition = { point, relativePoint, x, y }
end

local function CreateMover()
	mover = CreateFrame("Frame", nil, Anchor())
	mover:SetSize(WIDTH, 80)
	mover:SetPoint("TOP")
	mover:SetFrameStrata("DIALOG")
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetScript("OnDragStart", function()
		Anchor():StartMoving()
	end)
	mover:SetScript("OnDragStop", function()
		Anchor():StopMovingOrSizing()
		SavePosition()
	end)
	local bg = mover:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
	UI.AddBorder(mover)
	local text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOP", 0, -16)
	text:SetText("Notify's alerts appear here. Drag to move.")
	local done = UI.CreateFlatButton(mover, "Done", 22)
	done:SetWidth(80)
	done:SetSelected(true)
	done:SetPoint("BOTTOMRIGHT", -10, 10)
	done:SetScript("OnClick", function()
		mover:Hide()
	end)
	local reset = UI.CreateFlatButton(mover, "Reset Position", 22)
	reset:SetWidth(reset.text:GetStringWidth() + 22)
	reset:SetPoint("RIGHT", done, "LEFT", -6, 0)
	reset:SetScript("OnClick", function()
		NraKitDB.notifyCardPosition = nil
		Anchor():ClearAllPoints()
		Anchor():SetPoint("TOP", UIParent, "TOP", 0, -120)
	end)
end

-- Shows where the cards go, to drag somewhere else (Done hides it again).
function card.Move()
	if not mover then
		CreateMover()
	end
	mover:Show()
end
