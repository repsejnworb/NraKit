local _, ns = ...

-- A list on screen (the Reminders & To-Dos list, the Farm Goals tracker): one frame and one set
-- of options, so they behave, look and are set up the same way.
--
--   local list = UI.CreateListFrame({
--       name = "NraKitRemindersTracker",       -- its global name
--       prefix = "remindersList",              -- its options' keys (ns.ListOptions, below)
--       positionKey = "remindersTrackerPosition",
--       defaultPoint = { "TOPRIGHT", "TOPRIGHT", -260, -420 },
--       headerHeight = 28,
--       oldPosition = function(frame) ... end, -- optional: places it from an older saved place
--       resize = { widthKey, widthMin, widthMax }, -- optional: a grip to resize it (widthKey: its
--                                              -- width option, or a function returning it)
--   })
--   list.header    the header (a Button: put the title and buttons on it; drags the list)
--   list.scroll    the items' scroll area: fill list.scroll.content
--   list:Layout({ width, contentHeight, folded, alwaysHideHeader, headerWidth, minItemsHeight,
--                 contentWidth, gutter })
--                  after drawing the items: size, header, backgrounds, height (past which the
--                  items scroll, with room for the scroll marker on the right only then);
--                  list.contentWidth is then the items' width
--   list:ItemsRoom(state)   how tall the items can be before they scroll
--   list:ShowFaded(alpha)   show (fading in after combat); UI.FadeOut(list) hides it for combat
--
-- Its options (prefix .. suffix): HideHeader (the header shows while the mouse is near), Lock,
-- InCombat (show, fade, hide), Scale, Background, BackgroundSplit with HeaderBackground and ItemsBackground,
-- HoverBackground (backgrounds come up while the mouse is over it), Linger (how long what the
-- mouse brings up stays after it leaves), Alpha, AutoHeight (as tall as
-- its items, up to the screen's edge), Height, Grow ("down":
-- header on top; "up": header at the bottom, the list growing upwards).
--
-- The mouse near it brings up one thing, list.presence (0 to 1): the hidden header, the hover
-- background and whatever the list's own items fade with it (the Quest Tracker's sections out of
-- focus) come and go together, on one clock.
--
-- AttachTo and AttachSide keep a list beside another one (below, above, left or right of it):
-- it follows that one as it moves and grows, takes its place while it's hidden, and dragging
-- either moves them together. Lists attached together fade in and out as one.
--
-- It's held by the corner on the header's side (top-left, or bottom-left growing up), so folding
-- it or a shorter list leaves the header where it is. Its place is saved in screen units, so a
-- new size keeps that corner where it is.

local UI = ns.UI

local HOVER_MARGIN = 12 -- the mouse this near counts as over it (reaching for the header)
local PRESENCE_IN, PRESENCE_OUT = 0.15, 0.4 -- what the mouse brings up: fading in, and out after it stays
local ATTACH_GAP = 4 -- between lists attached to each other
local SNAP_WIDTH = 12 -- resizing this close to an attached list's width: the same width
local DOCK_RANGE = 40 -- dragging a list's edge this near another's: it docks there when let go

-- The lists on screen, for Attach to (a list's prefix -> its name in the choice).
local LIST_ORDER = { "questTrackerList", "remindersList", "farmGoalsList" }
local LIST_NAMES = { questTrackerList = "The Quest Tracker", remindersList = "The Reminders & To-Dos list",
	farmGoalsList = "The Farm Goals tracker" }
local LIST_MENU_NAMES = { questTrackerList = "The Quest Tracker", remindersList = "The Reminders & To-Dos List",
	farmGoalsList = "The Farm Goals Tracker" }
local LIST_POSITIONS = { questTrackerList = "questTrackerPosition", remindersList = "remindersTrackerPosition",
	farmGoalsList = "farmGoalsTrackerPosition" } -- (where each is saved: in its place before it's made)
local lists = {} -- prefix -> its frame, once made

local function Percent(value)
	return math.floor(value * 100 + 0.5) .. "%"
end

-- The options for a list, in this order, the same words for every list. spec: { noun ("list",
-- "tracker"), header (before the first), defaults = { [suffix] = value }, after = { options after
-- Overall opacity (its widths) } }.
function ns.ListOptions(prefix, spec)
	local noun = spec.noun or "list"
	local defaults = spec.defaults or {}
	local function Default(suffix, value)
		if defaults[suffix] ~= nil then
			return defaults[suffix]
		end
		return value
	end
	local options = {
		{
			key = prefix .. "HideHeader",
			header = spec.header,
			name = "Hide the header",
			description = ("Just the items. The header shows while the mouse is over the %s, to move, fold or use it. A folded %s keeps its header."):format(noun, noun),
			default = Default("HideHeader", false),
		},
		{
			key = prefix .. "Lock",
			name = "Lock in place",
			description = ("Stop the %s being dragged by accident."):format(noun),
			default = Default("Lock", false),
		},
		{
			key = prefix .. "InCombat",
			type = "choice",
			name = "In combat",
			description = ("How the %s shows while you're fighting. Faded or hidden, it keeps its place: lists attached to it stay where they are."):format(noun),
			default = Default("InCombat", "show"),
			choices = {
				{ "show", "As usual" },
				{ "fade", "Faded (back while the mouse is on it)" },
				{ "hide", "Hidden" },
			},
		},
		{
			key = prefix .. "CombatAlpha",
			type = "number",
			name = "Faded in combat to",
			description = ("With In combat set to Faded: how much of the %s shows in a fight while the mouse isn't on it. 0%% is gone until you point at it."):format(noun),
			default = Default("CombatAlpha", 0), min = 0, max = 0.8, step = 0.05, format = Percent,
		},
		{
			key = prefix .. "Scale",
			type = "number",
			name = "Size",
			description = ("How big the %s is."):format(noun),
			default = Default("Scale", 1), min = 0.6, max = 1.6, step = 0.05, format = Percent,
		},
		{
			key = prefix .. "Background",
			type = "number",
			name = "Background opacity",
			disabledBy = prefix .. "BackgroundSplit",
			description = ("Only the box behind the %s (and its border); the text stays clear. 0%% leaves just the text. Unless the header and items are set separately below."):format(noun),
			default = Default("Background", 0.95), min = 0, max = 1, step = 0.05, format = Percent,
		},
		{
			key = prefix .. "BackgroundSplit",
			name = "Header and items separately",
			description = "Set the background opacity of the header and of the items on their own, instead of one for both.",
			default = Default("BackgroundSplit", false),
		},
		{
			key = prefix .. "HeaderBackground",
			parent = prefix .. "BackgroundSplit",
			type = "number",
			name = "Header background opacity",
			description = "Only the box behind the header (and its border).",
			default = Default("HeaderBackground", 0.95), min = 0, max = 1, step = 0.05, format = Percent,
		},
		{
			key = prefix .. "ItemsBackground",
			parent = prefix .. "BackgroundSplit",
			type = "number",
			name = "Items background opacity",
			description = "Only the box behind the items (and its border).",
			default = Default("ItemsBackground", 0.95), min = 0, max = 1, step = 0.05, format = Percent,
		},
		{
			key = prefix .. "HoverBackground",
			type = "number",
			name = "On hover: background opacity",
			description = ("While the mouse is over the %s, its backgrounds (header and items) come up to at least this, so see-through items get a box while you work with them. Off: they stay as they are."):format(noun),
			default = Default("HoverBackground", 0.6), min = 0, max = 1, step = 0.05,
			format = function(value)
				return value == 0 and "Off" or Percent(value)
			end,
		},
		spec.sections and {
			key = prefix .. "SectionBackground",
			type = "number",
			name = "Section title background",
			description = ("The dark band behind each section's title, while the mouse isn't on the %s: 0%% leaves just the titles. Pointed at, it's all there (it comes and goes with the hover background)."):format(noun),
			default = Default("SectionBackground", 0), min = 0, max = 1, step = 0.05, format = Percent,
		} or false, -- (only lists with sections: taken out below otherwise)
		{
			key = prefix .. "Linger",
			type = "number",
			name = "Stays after the mouse leaves",
			description = ("How long what the mouse brings up (a hidden header, the hover background, the Quest Tracker's sections out of focus) stays once it leaves the %s. Then it all fades out together."):format(noun),
			default = Default("Linger", 1), min = 0.25, max = 3, step = 0.25,
			format = function(value)
				return ("%gs"):format(value)
			end,
		},
		{
			key = prefix .. "Alpha",
			type = "number",
			name = "Overall opacity",
			description = ("Fades the whole %s: text, icons and background together."):format(noun),
			default = Default("Alpha", 1), min = 0.2, max = 1, step = 0.05, format = Percent,
		},
	}
	for index = #options, 1, -1 do
		if not options[index] then
			table.remove(options, index)
		end
	end
	for _, option in ipairs(spec.after or {}) do
		table.insert(options, option)
	end
	table.insert(options, {
		key = prefix .. "AutoHeight",
		name = "Grow with its items",
		description = ("No height of its own: the %s is as tall as its items, up to the edge of the screen (then it scrolls). Only its width is yours to set."):format(noun),
		default = Default("AutoHeight", false),
	})
	table.insert(options, {
		key = prefix .. "Height",
		disabledBy = prefix .. "AutoHeight",
		type = "number",
		name = "Height",
		description = ("The most the %s grows to. With fewer items it's smaller; with more, scroll it with the mouse wheel."):format(noun),
		default = Default("Height", 300), min = 80, max = 800, step = 10,
	})
	table.insert(options, {
		key = prefix .. "Grow",
		type = "choice",
		name = "Grow",
		description = ("Which way the %s grows as it gets longer. The header stays where it is (also when you fold it)."):format(noun),
		default = Default("Grow", "down"),
		choices = {
			{ "down", "Down (header on top)" },
			{ "up", "Up (header at the bottom)" },
		},
	})
	local attachTo = { { "none", "Nothing: its own place" } }
	for _, other in ipairs(LIST_ORDER) do
		if other ~= prefix then
			table.insert(attachTo, { other, LIST_NAMES[other] })
		end
	end
	table.insert(options, {
		key = prefix .. "AttachTo",
		type = "choice",
		name = "Attach to",
		description = ("Keep the %s beside another list: it follows that one as it moves and grows, and takes its place while that one is hidden. Drag either to move both."):format(noun),
		default = "none",
		choices = attachTo,
	})
	table.insert(options, {
		key = prefix .. "AttachSide",
		type = "choice",
		name = "Attach on which side",
		description = ("Where the %s goes beside the list it's attached to."):format(noun),
		default = "below",
		choices = {
			{ "below", "Below it" },
			{ "above", "Above it" },
			{ "left", "To its left" },
			{ "right", "To its right" },
		},
	})
	return options
end

-- A section's title in a list on screen: a dark band fading to the right behind it, readable on
-- any ground with or without the list's background. Anchor the band, then the title on it
-- (UI.StyleSectionTitle). With its list, it follows the list's Section title backgrounds.
function UI.CreateSectionBand(parent, list)
	local band = parent:CreateTexture(nil, "BACKGROUND")
	band:SetHeight(18)
	band:SetColorTexture(1, 1, 1, 1)
	UI.SetBandAlpha(band, 1)
	if list then
		-- (its Section title backgrounds: always, or with the hover background)
		list.bands = list.bands or {}
		table.insert(list.bands, band)
		UI.SetBandAlpha(band, list:BandAlpha())
	end
	return band
end

-- How much of a band shows (0 to 1). Its gradient carries its own opacity (the game ignores a
-- texture's SetAlpha under one), so the gradient is set again with it.
function UI.SetBandAlpha(band, alpha)
	band.bandAlpha = alpha
	if CreateColor then
		band:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.45 * alpha), CreateColor(0, 0, 0, 0))
	end
	band:SetAlpha(alpha)
end

-- The title on a section's band: small, a shadow, in its colour (UI.HEADING unless it has its own).
function UI.StyleSectionTitle(text, color)
	text:SetFontObject("GameFontNormalSmall")
	text:SetTextColor(unpack(color or UI.HEADING))
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1)
end

-- A list's own settings on a menu (the cog): lock, header, combat, height, attach, in the
-- words of its settings (a menu reads in Title Case).
function UI.AddListMenu(root, prefix)
	for _, each in ipairs({ { "Lock", "Lock in Place" }, { "HideHeader", "Hide the Header" },
		{ "AutoHeight", "Grow with Its Items" } }) do
		local key = prefix .. each[1]
		root:CreateCheckbox(each[2], function()
			return ns:GetOption(key)
		end, function()
			ns:SetSetting(key, not ns:GetOption(key))
		end)
	end
	local inCombat = root:CreateButton("In Combat")
	for _, choice in ipairs({ { "show", "As Usual" }, { "fade", "Faded (Back on Hover)" }, { "hide", "Hidden" } }) do
		inCombat:CreateRadio(choice[2], function()
			return UI.CombatMode(prefix) == choice[1]
		end, function()
			ns:SetSetting(prefix .. "InCombat", choice[1])
		end)
	end
	local grow = root:CreateButton("Grow")
	for _, choice in ipairs({ { "down", "Down (Header on Top)" }, { "up", "Up (Header at the Bottom)" } }) do
		grow:CreateRadio(choice[2], function()
			return (ns:GetValue(prefix .. "Grow") or "down") == choice[1]
		end, function()
			ns:SetSetting(prefix .. "Grow", choice[1])
		end)
	end
	local attach = root:CreateButton("Attach To")
	attach:CreateRadio("Nothing (Its Own Place)", function()
		return (ns:GetValue(prefix .. "AttachTo") or "none") == "none"
	end, function()
		ns:SetSetting(prefix .. "AttachTo", "none")
	end)
	for _, other in ipairs(LIST_ORDER) do
		if other ~= prefix then
			attach:CreateRadio(LIST_MENU_NAMES[other], function()
				return ns:GetValue(prefix .. "AttachTo") == other
			end, function()
				ns:SetSetting(prefix .. "AttachTo", other)
			end)
		end
	end
	attach:CreateDivider()
	for _, choice in ipairs({ { "below", "Below It" }, { "above", "Above It" }, { "left", "To Its Left" },
		{ "right", "To Its Right" } }) do
		attach:CreateRadio(choice[2], function()
			return (ns:GetValue(prefix .. "AttachSide") or "below") == choice[1]
		end, function()
			ns:SetSetting(prefix .. "AttachSide", choice[1])
		end)
	end
end

-- The cog on a list's header: click for quick settings (spec.menu(root): the list's own, then
-- UI.AddListMenu and All Settings), right-click for all of them. spec: { title, settings (the
-- NraKit window's search), moduleKey, menu }. Anchor it yourself.
function UI.CreateListCog(frame, spec)
	local cog = CreateFrame("Button", nil, frame.header)
	cog:SetSize(16, 16)
	cog:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	cog.icon = cog:CreateTexture(nil, "ARTWORK")
	cog.icon:SetAllPoints()
	if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("questlog-icon-setting") then
		cog.icon:SetAtlas("questlog-icon-setting")
	else
		cog.icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
	end
	cog.icon:SetVertexColor(0.8, 0.8, 0.8)
	local function AllSettings()
		ns:OpenSettings(spec.settings, spec.moduleKey)
	end
	function cog.Menu(root)
		root:CreateTitle(spec.title)
		if spec.menu then
			spec.menu(root)
			root:CreateDivider()
		end
		UI.AddListMenu(root, frame.prefix)
		root:CreateDivider()
		root:CreateButton("All Settings...", AllSettings)
	end
	cog:SetScript("OnClick", function(self, button)
		GameTooltip:Hide()
		if button == "RightButton" then
			AllSettings()
		else
			MenuUtil.CreateContextMenu(self, function(_, root)
				cog.Menu(root)
			end)
		end
	end)
	cog:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 1)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip_SetTitle(GameTooltip, "Settings")
		GameTooltip_AddInstructionLine(GameTooltip, "Click: quick settings")
		GameTooltip_AddInstructionLine(GameTooltip, "Right-click: all settings")
		GameTooltip:Show()
	end)
	cog:SetScript("OnLeave", function(self)
		self.icon:SetVertexColor(0.8, 0.8, 0.8)
		GameTooltip_Hide()
	end)
	frame.cog = cog

	-- The link, left of the cog while it's attached: click to take it out (it stays where it is).
	-- Put what goes left of the cog against it (it's as good as gone while not attached).
	local link = CreateFrame("Button", nil, frame.header)
	link:SetHeight(16)
	link:SetPoint("RIGHT", cog, "LEFT", 0, 0)
	link.icon = link:CreateTexture(nil, "ARTWORK")
	link.icon:SetSize(14, 14)
	link.icon:SetPoint("LEFT")
	link.icon:SetTexture("Interface\\AddOns\\NraKit\\Media\\Link.png")
	link.icon:SetVertexColor(0.8, 0.8, 0.8)
	link:SetScript("OnClick", function()
		GameTooltip:Hide()
		ns:SetSetting(frame.prefix .. "AttachTo", "none")
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
	end)
	link:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 1)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip_SetTitle(GameTooltip, "Attached to " .. (LIST_NAMES[ns:GetValue(frame.prefix .. "AttachTo")] or "a list"):gsub("^The", "the"))
		GameTooltip_AddInstructionLine(GameTooltip, "Click: detach it (it stays where it is)")
		GameTooltip:Show()
	end)
	link:SetScript("OnLeave", function(self)
		self.icon:SetVertexColor(0.8, 0.8, 0.8)
		GameTooltip_Hide()
	end)
	frame.link = link
	frame:UpdateLink()
	return cog
end

-- A tooltip for something in a list on screen (owner: a row or tile in it): beside the list,
-- not over it, on the side with room (left of a list on the right half of the screen, else
-- right of it), its top level with the owner. Lists attached together count as one, so it
-- clears them all. Not in a list: fallback (default "ANCHOR_RIGHT").
function UI.ListTooltip(owner, fallback)
	local list = owner
	while list and not (list.prefix and lists[list.prefix] == list) do
		list = list:GetParent()
	end
	local top = owner:GetTop()
	if not (list and top) then
		GameTooltip:SetOwner(owner, fallback or "ANCHOR_RIGHT")
		return
	end
	-- The edges of it and the lists attached with it, in screen pixels.
	local left, right
	local root = list:Root()
	for _, each in pairs(lists) do
		if each == list or (each:IsShown() and each:Root() == root) then
			local scale = each:GetEffectiveScale()
			local l, r = each:GetLeft(), each:GetRight()
			if l and r then
				left = math.min(left or math.huge, l * scale)
				right = math.max(right or -math.huge, r * scale)
			end
		end
	end
	if not left then
		GameTooltip:SetOwner(owner, fallback or "ANCHOR_RIGHT")
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	local units = GameTooltip:GetEffectiveScale()
	local y = top * owner:GetEffectiveScale() / units
	local screen = UIParent:GetWidth() * UIParent:GetEffectiveScale()
	if (left + right) / 2 > screen / 2 then
		GameTooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left / units - 6, y)
	else
		GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right / units + 6, y)
	end
end

------------------------------------------------------------------------------
-- Docking by dragging: while a list is dragged, the others get a faint outline; the edge of one
-- it's near lights up, with where it would go; let go there and it's attached to that side.
------------------------------------------------------------------------------

-- A region's edges in UIParent's units (nil: not laid out).
local function Rect(region)
	local left, right, top, bottom = region:GetLeft(), region:GetRight(), region:GetTop(), region:GetBottom()
	if not (left and right and top and bottom) then
		return nil
	end
	local scale = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return { left = left * scale, right = right * scale, top = top * scale, bottom = bottom * scale }
end

-- A list's box: its frame and the strip where its hidden header shows.
local function Box(list)
	local rect = Rect(list)
	if rect and list.Strip then
		rect.top = rect.top + list:Strip("top") -- (in UIParent's units, like the rect)
		rect.bottom = rect.bottom - list:Strip("bottom")
	end
	return rect
end

-- Where `moving` would dock: { target, side, distance } for the nearest edge of another list in
-- range (not one of its own group: that would go round in a circle), else nil.
function UI.DockTarget(moving)
	local m = Box(moving)
	if not m or InCombatLockdown() then
		return nil
	end
	local best
	local root = moving:Root()
	for _, other in pairs(lists) do
		if other ~= moving and other:IsShown() and other:Root() ~= root then
			local o = Box(other)
			if o then
				local across = m.left < o.right and m.right > o.left -- (side by side: above or below)
				local along = m.bottom < o.top and m.top > o.bottom -- (one above the other: beside)
				local candidates = {
					{ "below", across and math.abs(m.top - o.bottom) },
					{ "above", across and math.abs(m.bottom - o.top) },
					{ "left", along and math.abs(m.right - o.left) },
					{ "right", along and math.abs(m.left - o.right) },
				}
				for _, each in ipairs(candidates) do
					local distance = each[2]
					if distance and distance <= DOCK_RANGE and (not best or distance < best.distance) then
						best = { target = other, side = each[1], distance = distance }
					end
				end
			end
		end
	end
	return best
end

local dockShown -- the outlines, the lit edge and the preview, while a list is dragged
local function DockFrames()
	if dockShown then
		return dockShown
	end
	dockShown = { outlines = {} }
	local edge = CreateFrame("Frame", nil, UIParent)
	edge:SetFrameStrata("HIGH")
	edge.bar = edge:CreateTexture(nil, "OVERLAY")
	edge.bar:SetAllPoints()
	edge.bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.9)
	edge:Hide()
	dockShown.edge = edge
	local preview = CreateFrame("Frame", nil, UIParent)
	preview:SetFrameStrata("HIGH")
	preview.fill = preview:CreateTexture(nil, "BACKGROUND")
	preview.fill:SetAllPoints()
	preview.fill:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.12)
	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		UI.AddLine(preview, side):SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.5)
	end
	preview:Hide()
	dockShown.preview = preview
	return dockShown
end

local function Outline(list)
	local frames = DockFrames()
	local outline = frames.outlines[list]
	if not outline then
		outline = CreateFrame("Frame", nil, list)
		outline:SetAllPoints()
		outline:SetFrameLevel(list:GetFrameLevel() + 30)
		for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
			UI.AddLine(outline, side):SetColorTexture(1, 1, 1, 0.35)
		end
		frames.outlines[list] = outline
	end
	return outline
end

-- While dragging: outlines on the lists it can dock to, the near edge lit, where it would go.
local function ShowDock(moving, dock)
	local frames = DockFrames()
	local root = moving:Root()
	for _, other in pairs(lists) do
		if other ~= moving and other:IsShown() and other:Root() ~= root then
			Outline(other):Show()
		elseif frames.outlines[other] then
			frames.outlines[other]:Hide()
		end
	end
	local edge, preview = frames.edge, frames.preview
	if not dock then
		edge:Hide()
		preview:Hide()
		return
	end
	local target, side = dock.target, dock.side
	local units = UIParent:GetEffectiveScale()
	local scale = moving:GetEffectiveScale() / units
	local width, height = moving:GetWidth() * scale, moving:GetHeight() * scale
	local o = Box(target)
	if (side == "below" or side == "above") and math.abs(width - (o.right - o.left)) <= SNAP_WIDTH then
		width = o.right - o.left -- (it'll snap to the same width)
	end
	edge:ClearAllPoints()
	preview:ClearAllPoints()
	-- (the lit edge on the target's box: past its hidden header's strip)
	local topStrip, bottomStrip = target:Strip("top"), target:Strip("bottom")
	preview:SetSize(width, height)
	if side == "below" then
		edge:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, 1 - bottomStrip / target:GetScale())
		edge:SetPoint("TOPRIGHT", target, "BOTTOMRIGHT", 0, 1 - bottomStrip / target:GetScale())
		edge:SetHeight(3)
		preview:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", o.left, o.bottom - ATTACH_GAP - moving:Strip("top"))
	elseif side == "above" then
		edge:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 0, -1 + topStrip / target:GetScale())
		edge:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", 0, -1 + topStrip / target:GetScale())
		edge:SetHeight(3)
		preview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", o.left, o.top + ATTACH_GAP + moving:Strip("bottom"))
	elseif side == "left" then
		edge:SetPoint("TOPRIGHT", target, "TOPLEFT", 1, 0)
		edge:SetPoint("BOTTOMRIGHT", target, "BOTTOMLEFT", 1, 0)
		edge:SetWidth(3)
		if moving.GrowsUp() then
			preview:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", o.left - ATTACH_GAP, o.bottom + moving:Strip("bottom"))
		else
			preview:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", o.left - ATTACH_GAP, o.top - moving:Strip("top"))
		end
	else
		edge:SetPoint("TOPLEFT", target, "TOPRIGHT", -1, 0)
		edge:SetPoint("BOTTOMLEFT", target, "BOTTOMRIGHT", -1, 0)
		edge:SetWidth(3)
		if moving.GrowsUp() then
			preview:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", o.right + ATTACH_GAP, o.bottom + moving:Strip("bottom"))
		else
			preview:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", o.right + ATTACH_GAP, o.top - moving:Strip("top"))
		end
	end
	edge:Show()
	preview:Show()
end

local function HideDock()
	if not dockShown then
		return
	end
	dockShown.edge:Hide()
	dockShown.preview:Hide()
	for _, outline in pairs(dockShown.outlines) do
		outline:Hide()
	end
end

-- The header's tooltip line about dragging it (Drag to move; docking; Shift-drag out of its group).
function UI.ListDragHint(frame)
	if frame.attachedTo or frame.attachWaiting then
		return "Drag: move it with the list it's attached to. Shift-drag: take it out (dock it elsewhere)"
	end
	return "Drag to move; near another list's edge, let go to dock to it"
end

-- Every list back in its saved place (another profile's).
function UI.PlaceLists()
	for _, list in pairs(lists) do
		list:Place()
	end
end

-- How a list shows in combat: "show", "fade" or "hide" (its InCombat option).
function UI.CombatMode(prefix)
	return ns:GetValue(prefix .. "InCombat") or "show"
end

-- Hide in combat (a checkbox) became In combat (a choice): on is Hidden.
function ns.MigrateLists(db)
	for prefix in pairs(LIST_NAMES) do
		local old = db[prefix .. "HideInCombat"]
		if old ~= nil and db[prefix .. "InCombat"] == nil then
			db[prefix .. "InCombat"] = old and "hide" or "show"
		end
		db[prefix .. "HideInCombat"] = nil
		db[prefix .. "SectionBands"] = nil -- (a choice for a while before it was a slider)
	end
end

-- In combat or not, for every list: "Faded" fades, and a list hidden for the fight lets go of
-- that (an attached one kept its place beside it) when it ends.
local combat = false
local combatEvents = CreateFrame("Frame")
combatEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
combatEvents:SetScript("OnEvent", function(_, event)
	combat = event == "PLAYER_REGEN_DISABLED"
	if not combat then
		for _, list in pairs(lists) do
			if list.combatHidden then
				list.combatHidden = nil
				list.PlaceAttached()
			end
		end
	end
end)

-- Whether one of the game's menus (a context menu) is open.
function UI.IsMenuOpen()
	local manager = Menu and Menu.GetManager and Menu.GetManager()
	return manager ~= nil and manager.IsAnyMenuOpen ~= nil and manager:IsAnyMenuOpen() == true
end

function UI.CreateListFrame(spec)
	local prefix, headerHeight = spec.prefix, spec.headerHeight or 28
	local function Value(suffix)
		return ns:GetValue(prefix .. suffix)
	end
	local function Option(suffix)
		return ns:GetOption(prefix .. suffix)
	end
	local function GrowsUp()
		return Value("Grow") == "up"
	end

	local frame = CreateFrame("Frame", spec.name, UIParent)
	frame.prefix = prefix
	frame.GrowsUp = GrowsUp
	frame:SetSize(200, 60)
	frame:SetFrameStrata("MEDIUM")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	-- Attached: dragging moves the list it's attached to (and so both); Shift-drag takes it out of
	-- its group. A list moved on its own (or a group by its first list) docks near another's edge.
	frame:SetScript("OnDragStart", function(self)
		if Option("Lock") then
			return
		end
		local attached = Value("AttachTo") ~= nil and Value("AttachTo") ~= "none"
		if attached and IsShiftKeyDown() and not InCombatLockdown() then
			-- Out of its group: where it is is its own place now.
			self.detached = true
			ns:SetSetting(prefix .. "AttachTo", "none")
		end
		local root = self:Root()
		if ns:GetOption(root.prefix .. "Lock") then
			return
		end
		self.dragging = root
		root:StartMoving()
	end)

	-- The list it's attached to, by its prefix, made or not (nil: its own place, also when they'd
	-- go round in a circle).
	function frame:AttachPrefix()
		local target = Value("AttachTo")
		if not (target and LIST_NAMES[target]) then
			return nil
		end
		local seen, each = { [prefix] = true }, target
		while each and LIST_NAMES[each] do
			if seen[each] then
				return nil
			end
			seen[each] = true
			each = ns:GetValue(each .. "AttachTo")
		end
		return target
	end
	-- That list's frame (nil also while it isn't made: one with nothing to show since the login).
	function frame:AttachTarget()
		local target = self:AttachPrefix()
		return target and lists[target]
	end
	-- Its section titles' bands: as much as set at rest, all of it with the mouse (Section title
	-- background).
	function frame:BandAlpha()
		local rest = Value("SectionBackground") or 0
		return rest + (1 - rest) * (self.presence or 0)
	end

	-- Shown, or hidden only for the fight (In combat: Hidden): it keeps its place for the lists
	-- beside it, so they don't move as a fight starts and ends.
	function frame:IsPresent()
		return self:IsShown() or self.combatHidden == true
	end

	-- Hidden for the fight: faded out, its place kept (ShowFaded brings it back).
	function frame:HideForCombat()
		self.combatHidden = true
		UI.FadeOut(self)
	end

	-- The link on its header (UI.CreateListCog): there while it's attached.
	function frame:UpdateLink()
		local link = self.link
		if link then
			local attached = self:AttachPrefix() ~= nil
			link:SetWidth(attached and 20 or 0.001)
			link.icon:SetShown(attached)
			link:EnableMouse(attached)
		end
	end

	-- Its box's extra on one edge ("top" or "bottom"), in UIParent's units: a hidden header shows
	-- just outside the list (above it growing down, under it growing up), so lists beside it keep
	-- that strip free.
	function frame:Strip(edge)
		if not self.headerHidden then
			return 0
		end
		return edge == (GrowsUp() and "bottom" or "top") and headerHeight * self:GetScale() or 0
	end

	-- What its place depends on: which list, which side, whether that one shows, which way it
	-- grows, both their hidden headers; for a list not made yet, its saved place.
	function frame:AttachKey()
		local target = self:AttachPrefix()
		if not target then
			return nil
		end
		local made = lists[target]
		if made then
			return tostring(made) .. (Value("AttachSide") or "below") .. tostring(made:IsPresent()) .. tostring(GrowsUp())
				.. tostring(made.GrowsUp()) .. tostring(made.headerHidden) .. tostring(self.headerHidden)
		end
		return "saved:" .. target .. tostring(GrowsUp())
	end
	-- The list at the end of the attached ones (itself when it isn't attached).
	function frame:Root()
		local root = self
		while root.attachedTo do
			root = root.attachedTo
		end
		return root
	end

	-- Held by the corner on the header's side; dragging can leave it held by another point: put
	-- it back. Saved in screen units (not the list's own, which change with its size).
	function frame:Pin()
		self:UpdateLink()
		if self.attachedTo then
			self:Place()
			return
		end
		local waiting = self.attachWaiting
		if waiting then
			-- Dragged while in the place of a list not made yet: that list's place moves.
			local left, top, bottom = self:GetLeft(), self:GetTop(), self:GetBottom()
			local saved = NraKitDB[LIST_POSITIONS[waiting]]
			if left and top and bottom and saved then
				local scale = self:GetScale()
				saved[3], saved[4] = left * scale, (GrowsUp() and bottom or top) * scale -- (as Place puts it)
			end
			self:Place()
			return
		end
		local up = GrowsUp()
		local left, edge = self:GetLeft(), up and self:GetBottom() or self:GetTop()
		if left and edge then
			local scale = self:GetScale()
			NraKitDB[spec.positionKey] = { up and "BOTTOMLEFT" or "TOPLEFT", "BOTTOMLEFT", left * scale, edge * scale, screen = true }
			self:Place()
		end
	end
	function frame:Place()
		self:UpdateLink()
		local target = self:AttachTarget()
		self.attachedTo = target
		self.attachKey = self:AttachKey()
		self.attachWaiting = nil
		local waiting = not target and self:AttachPrefix()
		local saved = waiting and NraKitDB[LIST_POSITIONS[waiting]]
		if saved and saved.screen then
			-- Attached to a list not made yet (nothing to show since the login): in its place, held
			-- by the same corner, until it's made.
			self.attachWaiting = waiting
			local scale = self:GetScale()
			self:ClearAllPoints()
			self:SetPoint(GrowsUp() and "BOTTOMLEFT" or "TOPLEFT", UIParent, "BOTTOMLEFT", saved[3] / scale, saved[4] / scale)
			return
		end
		if target then
			local side = Value("AttachSide") or "below"
			self:ClearAllPoints()
			if not target:IsPresent() then
				-- In its place: held by the same corner (the header's side).
				local corner = GrowsUp() and "BOTTOMLEFT" or "TOPLEFT"
				self:SetPoint(corner, target, target.GrowsUp() and "BOTTOMLEFT" or "TOPLEFT")
			elseif side == "above" then
				-- (their boxes apart: hidden headers between them keep their strips)
				local gap = ATTACH_GAP + target:Strip("top") + self:Strip("bottom")
				self:SetPoint("BOTTOMLEFT", target, "TOPLEFT", 0, gap / self:GetScale())
			elseif side == "left" or side == "right" then
				-- Beside it: their boxes level on its own header's side (tops growing down, bottoms
				-- growing up), so the header (also one hidden until pointed at) lines up with that edge.
				local edge = GrowsUp() and "BOTTOM" or "TOP"
				local y
				if edge == "TOP" then
					y = (target:Strip("top") - self:Strip("top")) / self:GetScale()
				else
					y = (self:Strip("bottom") - target:Strip("bottom")) / self:GetScale()
				end
				if side == "left" then
					self:SetPoint(edge .. "RIGHT", target, edge .. "LEFT", -ATTACH_GAP, y)
				else
					self:SetPoint(edge .. "LEFT", target, edge .. "RIGHT", ATTACH_GAP, y)
				end
			else
				local gap = ATTACH_GAP + target:Strip("bottom") + self:Strip("top")
				self:SetPoint("TOPLEFT", target, "BOTTOMLEFT", 0, -gap / self:GetScale())
			end
			return
		end
		local position = NraKitDB[spec.positionKey]
		if not position then
			return
		end
		local scale = position.screen and self:GetScale() or 1
		self:ClearAllPoints()
		self:SetPoint(position[1], UIParent, position[2], position[3] / scale, position[4] / scale)
	end
	frame:SetScript("OnDragStop", function(self)
		local moved = self.dragging or self
		local dock = self.dragging and moved:IsShown() and UI.DockTarget(moved)
		local detached = self.detached
		self.dragging, self.detached = nil, nil
		HideDock()
		moved:StopMovingOrSizing()
		moved:Pin()
		if dock then
			-- Docked: attached to that side (the same width when it's close, above or below).
			if dock.side == "below" or dock.side == "above" then
				local key = moved.WidthKey and moved.WidthKey()
				local width = dock.target:GetWidth() * dock.target:GetScale() / moved:GetScale()
				if key and math.abs(moved:GetWidth() - width) * moved:GetScale() <= SNAP_WIDTH then
					ns:SetSetting(key, math.floor(width + 0.5))
				end
			end
			ns:SetSetting(moved.prefix .. "AttachSide", dock.side)
			ns:SetSetting(moved.prefix .. "AttachTo", dock.target.prefix)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		elseif detached then
			ns:Print("Taken out of its group. Drag it near another list's edge to dock it again.")
		end
	end)
	local position = NraKitDB[spec.positionKey]
	if position then
		frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	elseif spec.oldPosition and spec.oldPosition(frame) then
		-- placed from where an older version kept it
	else
		local point = spec.defaultPoint or { "CENTER", "CENTER", 0, 0 }
		frame:SetPoint(point[1], UIParent, point[2], point[3], point[4])
	end
	frame:Pin() -- older saved places (and the default) by that corner too
	frame:Hide()

	-- Lists attached to this one follow it as it shows (beside it) and hides (in its place).
	local function PlaceAttached()
		for _, other in pairs(lists) do
			if other ~= frame and other:AttachTarget() == frame then
				other:Place()
			end
		end
	end
	frame.PlaceAttached = PlaceAttached
	frame:HookScript("OnShow", PlaceAttached)
	frame:HookScript("OnHide", PlaceAttached)
	lists[prefix] = frame
	frame:Place()
	PlaceAttached()

	-- Two backgrounds, behind the header and behind the items (set together or apart), each
	-- with a border fading with it. The edge where they meet is drawn once, by the more solid one.
	frame.headerBg = frame:CreateTexture(nil, "BACKGROUND")
	frame.headerBg:SetColorTexture(unpack(UI.BG))
	frame.itemsBg = frame:CreateTexture(nil, "BACKGROUND")
	frame.itemsBg:SetColorTexture(unpack(UI.BG))
	for _, key in ipairs({ "headerBorder", "itemsBorder" }) do
		local border = CreateFrame("Frame", nil, frame)
		border.sides = {}
		for _, side in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do
			border.sides[side] = UI.AddLine(border, side)
		end
		frame[key] = border
	end

	-- The header (placed by Layout: top, bottom growing up, or just outside when hidden).
	local header = CreateFrame("Button", nil, frame)
	header:SetHeight(headerHeight)
	header:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function()
		frame:GetScript("OnDragStart")(frame)
	end)
	header:SetScript("OnDragStop", function()
		frame:GetScript("OnDragStop")(frame)
	end)
	local highlight = header:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.04)
	frame.header = header
	frame.headerBg:SetParent(header)
	frame.headerBorder:SetParent(header)

	-- The items scroll (mouse wheel) when there are more than the list's height holds. Its
	-- marker: with see-through items, only while the mouse is over the list.
	frame.scroll = UI.CreateScrollArea(frame)
	function frame.scroll:ShowMarker()
		return (frame.itemsAlphaNow or 1) > 0.05 or (frame.presence or 0) > 0
	end

	-- The mouse over the list, or near it where a hidden header shows.
	-- The mouse near it, or near a list attached together with it (they fade as one).
	function frame:IsMouseNearGroup()
		if self:IsMouseNear() then
			return true
		end
		local root = self:Root()
		for _, other in pairs(lists) do
			if other ~= self and other:IsShown() and other:Root() == root and other:IsMouseNear() then
				return true
			end
		end
		return false
	end

	function frame:IsMouseNear()
		local up, margin = GrowsUp(), HOVER_MARGIN
		local top = up and margin or headerHeight + margin
		local bottom = up and -(headerHeight + margin) or -margin
		return self:IsMouseOver(top, bottom, -margin, margin)
			or (self.header:IsShown() and self.header:IsMouseOver(margin, -margin, -margin, margin))
	end

	-- The mouse near (or near a moment ago, Linger): what it brings up stays.
	function frame:MouseStays()
		return GetTime() - (self.nearAt or -math.huge) < (Value("Linger") or 1)
	end

	-- A hidden header: there while the mouse stays, fading with the rest (so it can still be
	-- reached past a tooltip).
	function frame:ApplyHeader()
		if self.headerHidden then
			local presence = self.presence or 0
			self.header:SetAlpha(presence)
			self.header:SetShown(presence > 0 or self:MouseStays())
		end
	end

	-- One clock for everything the mouse brings up: in quickly, out after it stays.
	frame:SetScript("OnUpdate", function(self, elapsed)
		local near = self:IsMouseNearGroup()
		-- A menu opened from it (the cog, a row's right-click) keeps it up while it's open: the
		-- mouse is on the menu, and the menu closes when what it was opened from hides.
		local menuOpen = UI.IsMenuOpen()
		if menuOpen and self.menuMine == nil then
			self.menuMine = near
		elseif not menuOpen then
			self.menuMine = nil
		end
		if near or self.menuMine then
			self.nearAt = GetTime()
		end
		local mix = self.presence or 0
		local target = self:MouseStays() and 1 or 0
		if mix ~= target then
			local step = (elapsed or 0) / (target > mix and PRESENCE_IN or PRESENCE_OUT)
			self.presence = target > mix and math.min(1, mix + step) or math.max(0, mix - step)
			self:ApplyBackgrounds()
		end
		self:ApplyHeader()
		-- In combat, Faded: down to its CombatAlpha, back with the mouse (on the same clock).
		local factor = 1
		if combat and UI.CombatMode(prefix) == "fade" then
			local faded = Value("CombatAlpha") or 0
			factor = faded + (1 - faded) * (self.presence or 0)
		end
		local changed = factor ~= (self.combatFactor or 1)
		self.combatFactor = factor
		-- (also once a fade in or out is over: it ends on the overall opacity)
		local want = (Value("Alpha") or 1) * factor
		if not UI.IsFading(self) and math.abs(self:GetAlpha() - want) > 0.001 then
			self:SetAlpha(want)
		end
		if changed and self.OnCombatFade then
			self.OnCombatFade(factor)
		end
		-- Dragged: where it would dock.
		if self.dragging then
			ShowDock(self.dragging, self.dragging:IsShown() and UI.DockTarget(self.dragging))
		end
		-- The resize grip: only while the mouse brings things up (faded out with the rest).
		if self.grip then
			self.grip:SetAlpha(self.presence or 0)
		end
	end)

	-- The backgrounds (together or apart), brought up to the hover opacity while the mouse is
	-- over the list.
	function frame:ApplyBackgrounds()
		local headerAlpha = Value("Background") or 0.95
		local itemsAlpha = headerAlpha
		if Option("BackgroundSplit") then
			headerAlpha = Value("HeaderBackground") or 0.95
			itemsAlpha = Value("ItemsBackground") or 0.95
		end
		local hover, mix = Value("HoverBackground") or 0, self.presence or 0
		if hover > 0 and mix > 0 then
			headerAlpha = headerAlpha + (math.max(headerAlpha, hover) - headerAlpha) * mix
			itemsAlpha = itemsAlpha + (math.max(itemsAlpha, hover) - itemsAlpha) * mix
		end
		self.headerBg:SetAlpha(headerAlpha / UI.BG[4])
		self.itemsBg:SetAlpha(itemsAlpha / UI.BG[4])
		self.itemsAlphaNow = itemsAlpha
		self.scroll:UpdateThumb()
		self.headerBorder:SetAlpha(math.min(1, headerAlpha * 2))
		self.itemsBorder:SetAlpha(math.min(1, itemsAlpha * 2))
		local bandAlpha = self:BandAlpha()
		for _, band in ipairs(self.bands or {}) do
			if band.bandAlpha ~= bandAlpha then
				UI.SetBandAlpha(band, bandAlpha)
			end
		end
		local up = GrowsUp()
		local headerSeam, itemsSeam = up and "TOP" or "BOTTOM", up and "BOTTOM" or "TOP"
		local headerDraws = self.folded or headerAlpha >= itemsAlpha
		for _, side in ipairs({ "TOP", "BOTTOM" }) do
			self.headerBorder.sides[side]:SetShown(side ~= headerSeam or headerDraws or self.headerHidden)
			self.itemsBorder.sides[side]:SetShown(side ~= itemsSeam or not headerDraws or self.headerHidden)
		end
	end

	-- Size, header, backgrounds and height, after the items are drawn (state.contentHeight: how
	-- tall they are). state.alwaysHideHeader: hidden whatever the setting (Farm Goals' Icons);
	-- state.headerWidth: at least this wide (a narrow list's header keeps room for its buttons).
	function frame:Layout(state)
		local width = state.width or 200
		self:SetWidth(width)
		local scale = Value("Scale") or 1
		if scale ~= self:GetScale() then
			self:SetScale(scale)
			self:Place() -- the same corner, at the new size
		end
		-- Attached (to another list, another side...), or not any more: where it is now is its own.
		local target = self:AttachTarget()
		if self:AttachKey() ~= self.attachKey or target ~= self.attachedTo then
			if (self.attachedTo or self.attachWaiting) and not self:AttachPrefix() then
				self.attachedTo, self.attachWaiting = nil, nil
				self:Pin()
			else
				self:Place()
			end
		end
		if not UI.IsFading(self) then
			self:SetAlpha((Value("Alpha") or 1) * (self.combatFactor or 1))
		end
		local folded = state.folded == true
		local headerHidden = self:HeaderHiddenFor(state)
		self.folded = folded
		self.itemsBorder:SetShown(not folded)
		local up = GrowsUp()
		local layout = (up and "up" or "down") .. (headerHidden and " hidden" or "")
		if layout ~= self.layout then
			local growChanged = self.layout == nil or (self.layout:find("^up") ~= nil) ~= up
			local wasHidden = self.layout ~= nil and self.layout:find("hidden") ~= nil
			self.layout = layout
			-- The header moves between just outside the list (hidden) and inside it (shown, also
			-- when folded): shift the list by its height so neither the header nor the items move.
			local saved = NraKitDB[spec.positionKey]
			if not growChanged and wasHidden ~= headerHidden and saved and saved.screen and not self.attachedTo
				and not self.attachWaiting then
				local shift = headerHeight * self:GetScale() * (headerHidden and -1 or 1)
				saved[4] = saved[4] + (up and -shift or shift)
				self:Place()
			end
			self.header:ClearAllPoints()
			if headerHidden then
				self.header:SetPoint(up and "TOPLEFT" or "BOTTOMLEFT", self, up and "BOTTOMLEFT" or "TOPLEFT")
			else
				self.header:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT")
			end
			self.itemsBg:ClearAllPoints()
			local inset = headerHidden and 0 or headerHeight
			self.itemsBg:SetPoint("TOPLEFT", 0, up and 0 or -inset)
			self.itemsBg:SetPoint("BOTTOMRIGHT", 0, up and inset or 0)
			self.headerBg:ClearAllPoints()
			self.headerBg:SetAllPoints(self.header)
			self.headerBorder:ClearAllPoints()
			self.headerBorder:SetAllPoints(self.header)
			self.itemsBorder:ClearAllPoints()
			self.itemsBorder:SetAllPoints(self.itemsBg)
			if growChanged then
				self:Pin() -- by the corner on the header's side
			end
		end
		self.header:SetWidth(math.max(width, state.headerWidth or 0))
		local hiddenChanged = self.headerHidden ~= headerHidden
		self.headerHidden = headerHidden
		if hiddenChanged then
			-- Its box changed: where it sits beside another, and where the ones beside it sit.
			if self:AttachKey() ~= self.attachKey then
				self:Place()
			end
			self.PlaceAttached()
		end
		if not headerHidden then
			self.header:SetAlpha(1)
			self.header:Show()
		else
			self:ApplyHeader()
		end
		self:ApplyBackgrounds()
		self.scroll:SetShown(not folded)
		self:PlaceGrip(folded)
		if folded then
			self:SetHeight(headerHeight)
			return
		end
		-- As tall as the items, up to the list's height; past that they scroll.
		local itemsHeight = state.contentHeight or 0
		local top = headerHidden and 0 or headerHeight
		local maxHeight = math.max(self:MaxHeight(), top + (state.minItemsHeight or 24))
		-- Room on the right for the scroll marker only when they scroll (none: Icons); the items
		-- end 6 in otherwise. self.contentWidth: how wide they are.
		self.scrolls = top + itemsHeight + 4 > maxHeight
		local gutter = self.scrolls and (state.gutter or 9) or 0
		if gutter ~= self.gutter then
			self.gutter = gutter
			self.scroll:ClearAllPoints()
			self.scroll:SetPoint("TOPLEFT", self.itemsBg, "TOPLEFT", 0, -2)
			self.scroll:SetPoint("BOTTOMRIGHT", self.itemsBg, "BOTTOMRIGHT", -gutter, 2)
		end
		self.contentWidth = state.contentWidth or (width - (self.scrolls and gutter + 3 or 6))
		self.scroll.content:SetWidth(self.contentWidth)
		self.scroll.content:SetHeight(math.max(itemsHeight, 1))
		self:SetHeight(math.min(top + itemsHeight + 4, maxHeight))
		self.scroll:SetScroll(self.scroll:GetVerticalScroll())
	end

	function frame:HeaderHiddenFor(state)
		return (Option("HideHeader") or state.alwaysHideHeader == true) and state.folded ~= true
	end

	-- The most it's tall: its Height, or with Grow with its items, up to the screen's edge on its
	-- growing side.
	function frame:MaxHeight()
		if not Option("AutoHeight") then
			return Value("Height") or 300
		end
		local saved, scale = NraKitDB[spec.positionKey], Value("Scale") or 1
		-- (its saved place is in screen units: the list's own times its size; attached, where it is)
		local up = GrowsUp()
		local edge = saved and saved.screen and saved[4] or (up and 0 or UIParent:GetHeight())
		if self.attachedTo or self.attachWaiting then
			local now = up and self:GetBottom() or self:GetTop()
			edge = now and now * self:GetScale() or edge
		end
		local room = up and (UIParent:GetHeight() - edge) or edge
		return room / scale - 8
	end

	-- How tall the items can be before they scroll (for a list sharing that room out itself).
	function frame:ItemsRoom(state)
		return self:MaxHeight() - (self:HeaderHiddenFor(state or {}) and 0 or headerHeight) - 4
	end

	-- The resize grip: at the corner away from the header (bottom-right, or top-right growing up),
	-- while it isn't locked. Dragging sets its width (spec.resize.widthKey: its option; a
	-- function for one that changes) and, unless it grows with its items, its height.
	local resize = spec.resize
	if resize then
		local grip = CreateFrame("Button", nil, frame)
		grip:SetSize(16, 16)
		grip:SetFrameLevel(frame:GetFrameLevel() + 10)
		grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
		grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
		grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
		local function WidthKey()
			return type(resize.widthKey) == "function" and resize.widthKey() or resize.widthKey
		end
		frame.WidthKey = WidthKey
		local function Clamp(value, low, high)
			return math.max(low, math.min(high, value))
		end
		grip:SetScript("OnMouseDown", function(self, button)
			if button ~= "LeftButton" then
				return
			end
			local x, y = GetCursorPosition()
			local key = WidthKey()
			self.start = { x = x, y = y, width = key and ns:GetValue(key) or frame:GetWidth(),
				height = Value("Height") or frame:GetHeight(), up = GrowsUp() }
			self:SetScript("OnUpdate", function(grabber)
				local start = grabber.start
				local cursorX, cursorY = GetCursorPosition()
				local units = frame:GetEffectiveScale()
				local dx, dy = (cursorX - start.x) / units, (cursorY - start.y) / units
				local widthKey = WidthKey()
				if widthKey then
					local width = math.floor(Clamp(start.width + dx, resize.widthMin or 150, resize.widthMax or 600) + 0.5)
					width = frame:SnapWidth(width, resize.widthMin or 150, resize.widthMax or 600)
					if width ~= ns:GetValue(widthKey) then
						ns:SetSetting(widthKey, width)
					end
				end
				if not Option("AutoHeight") then
					local height = math.floor(Clamp(start.height + (start.up and dy or -dy), 80, 800) + 0.5)
					if height ~= Value("Height") then
						ns:SetSetting(prefix .. "Height", height)
					end
				end
			end)
		end)
		grip:SetScript("OnMouseUp", function(self)
			self:SetScript("OnUpdate", nil)
			self.start = nil
		end)
		grip:SetScript("OnEnter", function(self)
			UI.ShowTooltip(self, "Resize", Option("AutoHeight") and "Drag to set its width (its height follows its items)."
				or "Drag to set its width and height.")
		end)
		grip:SetScript("OnLeave", GameTooltip_Hide)
		frame.grip = grip
	end

	-- Resizing beside a list it's attached to (or that's attached to it): close to that one's
	-- width, the same width (they line up).
	function frame:SnapWidth(width, low, high)
		for _, other in pairs(lists) do
			if other ~= self and other:IsShown() and (self.attachedTo == other or other.attachedTo == self) then
				local same = math.floor(other:GetWidth() * other:GetScale() / self:GetScale() + 0.5)
				if math.abs(width - same) <= SNAP_WIDTH and same >= low and same <= high then
					return same
				end
			end
		end
		return width
	end

	function frame:PlaceGrip(folded)
		local grip = self.grip
		if not grip then
			return
		end
		grip:SetShown(not folded and not Option("Lock"))
		local up = GrowsUp()
		grip:ClearAllPoints()
		grip:SetPoint(up and "TOPRIGHT" or "BOTTOMRIGHT", up and -1 or -1, up and -1 or 1)
		-- The grabber's picture points down-right: flipped for the top-right corner.
		for _, texture in ipairs({ grip:GetNormalTexture(), grip:GetHighlightTexture(), grip:GetPushedTexture() }) do
			if texture then
				texture:SetTexCoord(0, 1, up and 1 or 0, up and 0 or 1)
			end
		end
	end

	-- Coming back after combat (or while fading out for it): fade in. Otherwise just show.
	function frame:ShowFaded(alpha)
		self.combatHidden = nil
		if self.fadeIn or UI.IsFadingOut(self) then
			self.fadeIn = nil
			UI.FadeIn(self, (alpha or Value("Alpha") or 1) * (self.combatFactor or 1))
		else
			self:Show()
		end
	end

	return frame
end
