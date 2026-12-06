local _, ns = ...

-- Shared look for NraKit's windows (settings, inventory browser): a dark flat panel
-- with hairline borders and an orange accent, like the Campfire Timer bar.

local UI = {}
ns.UI = UI

UI.TITLE_HEIGHT = 34
UI.PAD = 12
-- NraKit's main windows (settings, inventory, goals, notes) share one size, so switching
-- tabs looks like one window changing pages.
UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT = 800, 560

UI.BG = { 0.04, 0.04, 0.06, 0.95 }
UI.EDGE = { 1, 1, 1, 0.1 }
UI.PANEL = { 1, 1, 1, 0.03 }
UI.ACCENT = { 1, 0.6, 0.2 }
UI.GOLD = { 1, 0.82, 0 }
UI.GREY = { 0.6, 0.6, 0.6 }
UI.TEXT = { 0.78, 0.78, 0.78 }
UI.TEXT_DIM = { 0.5, 0.5, 0.5 }
-- Lists on screen (the Quest Tracker, Reminders, Farm Goals) read alike with these.
UI.HEADING = { 0.9, 0.86, 0.76 } -- a section's title, on its band (UI.CreateSectionBand)
UI.SUBHEADING = { 0.78, 0.76, 0.7 } -- a lighter title inside a section (a zone in Quests)
UI.TEXT_SOFT = { 0.66, 0.66, 0.66 } -- the line under a title (objectives): the titles lead
UI.TEXT_FAINT = { 0.45, 0.45, 0.45 } -- done and out of the way
UI.COUNT = "|cff8c8c8c" -- how many, after a section's title
UI.DONE = { 0.35, 1, 0.35 } -- finished, here and now (brighter than the game's green for easy quests)
UI.DONE_QUIET = { 0.55, 0.78, 0.55 } -- finished, but later or elsewhere

-- A quest's difficulty colour (grey, green, yellow, orange, red), as the game's quest log has it:
-- the game's answer for that quest. Forever's colour by level alone (GetQuestDifficultyColor)
-- draws the grey line elsewhere: a quest it greys can be green to the game. That only when the
-- game's answer isn't there.
function UI.QuestColor(questID, level)
	local info = type(C_PlayerInfo) == "table" and C_PlayerInfo.GetContentDifficultyQuestForPlayer
	if questID and questID > 0 and info and GetDifficultyColor then
		local ok, difficulty = pcall(info, questID)
		if ok and difficulty ~= nil and not (issecretvalue and issecretvalue(difficulty)) then
			local color = GetDifficultyColor(difficulty)
			if type(color) == "table" and color.r then
				return color
			end
		end
	end
	if level and level > 0 and GetQuestDifficultyColor then
		return GetQuestDifficultyColor(level)
	end
end

local function Edge(parent, layer)
	local texture = parent:CreateTexture(nil, layer or "BORDER")
	texture:SetColorTexture(unpack(UI.EDGE))
	return texture
end

function UI.AddBorder(parent)
	local top, bottom, left, right = Edge(parent), Edge(parent), Edge(parent), Edge(parent)
	top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(1)
	left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(1)
	right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(1)
end

-- A one-pixel line along one side of a frame ("TOP", "BOTTOM", "LEFT" or "RIGHT").
function UI.AddLine(parent, side)
	local line = Edge(parent)
	if side == "TOP" or side == "BOTTOM" then
		line:SetPoint(side .. "LEFT"); line:SetPoint(side .. "RIGHT"); line:SetHeight(1)
	else
		line:SetPoint("TOP" .. side); line:SetPoint("BOTTOM" .. side); line:SetWidth(1)
	end
	return line
end

function UI.ShowTooltip(owner, title, text)
	if not title then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, title)
	if text then
		GameTooltip_AddNormalLine(GameTooltip, text, true)
	end
	GameTooltip:Show()
end

-- Widget pools for content that is rebuilt on every render.
-- pool:Acquire(kind, create) reuses a released widget of that kind or calls create().
function UI.CreatePool()
	local kinds = {}
	local pool = {}
	function pool:Acquire(kind, create)
		local entry = kinds[kind]
		if not entry then
			entry = { free = {}, used = {} }
			kinds[kind] = entry
		end
		local widget = table.remove(entry.free) or create()
		table.insert(entry.used, widget)
		widget:ClearAllPoints()
		widget:Show()
		return widget
	end
	function pool:ReleaseAll()
		for _, entry in pairs(kinds) do
			for _, widget in ipairs(entry.used) do
				widget:Hide()
				table.insert(entry.free, widget)
			end
			wipe(entry.used)
		end
	end
	return pool
end

------------------------------------------------------------------------------
-- Tabs: NraKit's main windows act as one app. Each registers a tab (UI.RegisterTab);
-- a window made with a tab key gets "NraKit" and the tab strip in its title bar. Only
-- one is open at a time, always at the same place (NraKitDB.windowPosition, saved when
-- one is dragged), so switching tabs looks like one window changing pages.
--
-- Only the tabs of features that are on show (and the one you're on); when they don't fit in
-- the title bar they wrap onto more rows, and the window grows by that much so what's in it
-- keeps its size. Opening a window whose feature is off (its command, UI.ShowTab) shows a page
-- saying what the feature does, with a button to turn it on (which then opens the real
-- window). The strips follow features being switched on and off (UI.RefreshTabs, called by
-- Settings.lua).
------------------------------------------------------------------------------

local tabs = {} -- { key, label, menuLabel, order, frameName, open, module }
local tabWindows = {} -- tab key -> frame
local RefreshTabStrip, ShowOffPage

-- tab = { key, label, richLabel? (with colour codes, shown while its feature is on), menuLabel?
--         (addon button menu), order, frameName,
--         open = function() shows the window end, module = key of the feature it belongs to (optional) }
function UI.RegisterTab(tab)
	table.insert(tabs, tab)
	table.sort(tabs, function(a, b)
		return a.order < b.order
	end)
end

function UI.IsTabOn(tab)
	return not tab.module or ns:IsModuleEnabled(tab.module)
end

-- Every tab, in order; with onlyOn, just those whose feature is on (the addon button's menu).
function UI.GetTabs(onlyOn)
	local list = {}
	for _, tab in ipairs(tabs) do
		if not onlyOn or UI.IsTabOn(tab) then
			table.insert(list, tab)
		end
	end
	return list
end

function UI.ShowTab(key)
	for _, tab in ipairs(tabs) do
		if tab.key == key then
			if not UI.IsTabOn(tab) then
				ShowOffPage(tab)
				return true
			end
			local frame = _G[tab.frameName]
			if not (frame and frame:IsShown()) then
				tab.open()
			end
			return true
		end
	end
	return false
end

-- A feature was switched on or off: redraw the open window's tabs. The "feature is off" page
-- turns into the real window when its feature comes on, and a window whose feature goes off
-- turns into that page.
function UI.RefreshTabs()
	for key, frame in pairs(tabWindows) do
		if frame:IsShown() then
			local tab
			for _, each in ipairs(tabs) do
				if each.key == frame.tabKey then
					tab = each
				end
			end
			if tab and key == "_off" and UI.IsTabOn(tab) then
				tab.open()
			elseif tab and key ~= "_off" and not UI.IsTabOn(tab) then
				ShowOffPage(tab)
			else
				RefreshTabStrip(frame)
			end
		end
	end
end

-- Docked: NraKit's windows open beside another frame (the auction house) instead of where
-- they usually are, whichever tab; dragging one while docked moves them for that visit only.
local dock -- { anchor, x (gap right of it), position = { point, relativePoint, x, y } after a drag }

local function SavePosition(frame)
	local point, _, relativePoint, x, y = frame:GetPoint()
	if dock then
		dock.position = point and { point, relativePoint, x, y }
		return
	end
	if point then
		NraKitDB.windowPosition = { point, relativePoint, x, y }
	end
end

local function ApplyPosition(frame)
	if dock then
		frame:ClearAllPoints()
		if dock.position then
			frame:SetPoint(dock.position[1], UIParent, dock.position[2], dock.position[3], dock.position[4])
		else
			frame:SetPoint("TOPLEFT", dock.anchor, "TOPRIGHT", dock.x or 4, 0)
		end
		return
	end
	local position = NraKitDB.windowPosition
	if position then
		frame:ClearAllPoints()
		frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	end
end

-- Docks NraKit's windows beside `anchor`, `x` right of it (default 4; e.g. past a window's
-- side tabs). See dock above.
function UI.Dock(anchor, x)
	dock = { anchor = anchor, x = x }
end

function UI.IsDocked()
	return dock ~= nil
end

-- What it's docked to, and how far right of it (nil when not docked).
function UI.DockAnchor()
	if dock then
		return dock.anchor, dock.x or 4
	end
end

-- Moves the dock to another frame (e.g. beside an open mail instead of the mailbox); the open
-- window follows, unless you've dragged it.
function UI.MoveDock(anchor, x)
	if not dock then
		return
	end
	dock.anchor, dock.x = anchor, x
	if not dock.position then
		for _, frame in pairs(tabWindows) do
			if frame:IsShown() then
				ApplyPosition(frame)
			end
		end
	end
end

-- Undocks: the open window closes (it went with what it was docked to), and the next one
-- opens where NraKit's windows usually are.
function UI.Undock()
	if not dock then
		return
	end
	dock = nil
	for _, frame in pairs(tabWindows) do
		if frame:IsShown() then
			frame:Hide()
		end
		if NraKitDB.windowPosition then
			ApplyPosition(frame)
		else
			frame:ClearAllPoints()
			frame:SetPoint("CENTER")
		end
	end
end

local TAB_GAP = 2
local TAB_ROW = 26 -- each row of tabs after the first makes the title bar this much taller

-- A title bar with this many rows of tabs: taller by the extra rows, and the window with it.
local function SetTabRows(frame, rows)
	local extra = (rows - 1) * TAB_ROW
	frame.tabStrip.rows = rows
	frame.titleBar:SetHeight(UI.TITLE_HEIGHT + extra)
	frame:SetHeight(frame.baseHeight + extra)
	frame.body:SetPoint("TOPLEFT", frame.sidebarWidth, -UI.TITLE_HEIGHT - 1 - extra)
	if frame.sidebar then
		frame.sidebar:SetPoint("TOPLEFT", 0, -UI.TITLE_HEIGHT - extra)
	end
end

function RefreshTabStrip(frame)
	local strip = frame.tabStrip
	for _, button in ipairs(strip.buttons) do
		button:Hide()
	end
	-- Rows start right of "NraKit" and end before the close button. Tabs that don't fit on one
	-- row are shared out evenly (not a full row and a stray tab).
	local start = UI.PAD + 2 + frame.title:GetStringWidth() + 18
	local limit = frame:GetWidth() - 40
	local placed, total, index = {}, 0, 0
	for _, tab in ipairs(UI.GetTabs()) do
		if UI.IsTabOn(tab) or tab.key == frame.tabKey then
			index = index + 1
			local button = strip.buttons[index]
			if not button then
				button = UI.CreateFlatButton(frame.titleBar, "", 22)
				button:SetScript("OnClick", function(self)
					if UI.ShowTab(self.tabKey) then
						PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
					end
				end)
				strip.buttons[index] = button
			end
			button.tabKey = tab.key
			-- richLabel: the label with colours, while its feature is on.
			button.text:SetText(tab.richLabel and UI.IsTabOn(tab) and tab.richLabel or tab.label)
			local width = button.text:GetStringWidth() + 22
			button:SetWidth(width)
			button:SetSelected(tab.key == frame.tabKey)
			table.insert(placed, { button = button, width = width })
			total = total + width + TAB_GAP
		end
	end
	local rows = math.max(1, math.ceil(total / (limit - start)))
	local share = total / rows
	local x, row, used = start, 0, 0
	for _, each in ipairs(placed) do
		-- Each tab goes on the row its middle falls in; a row that's full wraps anyway.
		local wanted = math.min(rows - 1, math.floor((used + each.width / 2) / share))
		if (wanted > row or x + each.width > limit) and x > start then
			row, x = row + 1, start
		end
		each.button.tabRow = row
		each.button:ClearAllPoints()
		each.button:SetPoint("LEFT", frame.titleBar, "TOPLEFT", x, -UI.TITLE_HEIGHT / 2 - 1 - row * TAB_ROW)
		each.button:Show()
		x = x + each.width + TAB_GAP
		used = used + each.width + TAB_GAP
	end
	SetTabRows(frame, row + 1)
end

-- Showing one tab window closes the others and puts it where they were.
local function OnTabWindowShow(frame)
	for _, other in pairs(tabWindows) do
		if other ~= frame and other:IsShown() then
			other:Hide()
		end
	end
	ApplyPosition(frame)
	RefreshTabStrip(frame)
end

-- A movable window with a title bar and a left sidebar (none if sidebarWidth is 0). Esc closes it.
-- Returns the frame; frame.titleBar, frame.title, frame.sidebar and frame.body
-- (the area right of the sidebar) are for the caller to fill. With tabKey it's one of
-- NraKit's main windows: titled "NraKit" with the tab strip (see UI.RegisterTab).
-- Callers add OnShow/OnHide handlers with HookScript, not SetScript.
function UI.CreateWindow(globalName, titleText, width, height, sidebarWidth, tabKey)
	local frame = CreateFrame("Frame", globalName, UIParent)
	frame:SetSize(width, height)
	frame:SetPoint("CENTER")
	-- HIGH: above the game's windows (bank, auction house...), below its pop-ups (DIALOG:
	-- "Clean up your bank?", delete confirmations), which must show in front.
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:Hide()
	table.insert(UISpecialFrames, globalName)

	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(unpack(UI.BG))
	UI.AddBorder(frame)

	local titleBar = CreateFrame("Frame", nil, frame)
	titleBar:SetPoint("TOPLEFT")
	titleBar:SetPoint("TOPRIGHT")
	titleBar:SetHeight(UI.TITLE_HEIGHT)
	titleBar:EnableMouse(true)
	titleBar:RegisterForDrag("LeftButton")
	titleBar:SetScript("OnDragStart", function()
		frame:StartMoving()
	end)
	titleBar:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		if tabKey then
			SavePosition(frame)
		end
	end)
	UI.AddLine(titleBar, "BOTTOM")
	frame.titleBar = titleBar

	-- The title and close button stay on the first row when tabs take more (RefreshTabStrip).
	local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("LEFT", titleBar, "TOPLEFT", UI.PAD + 2, -UI.TITLE_HEIGHT / 2)
	title:SetText(titleText)
	title:SetTextColor(unpack(UI.ACCENT))
	frame.title = title

	local close = CreateFrame("Button", nil, titleBar, "UIPanelCloseButtonNoScripts")
	close:SetPoint("RIGHT", titleBar, "TOPRIGHT", -4, -UI.TITLE_HEIGHT / 2)
	close:SetScript("OnClick", function()
		frame:Hide()
	end)

	if sidebarWidth > 0 then
		local sidebar = CreateFrame("Frame", nil, frame)
		sidebar:SetPoint("TOPLEFT", 0, -UI.TITLE_HEIGHT)
		sidebar:SetPoint("BOTTOMLEFT")
		sidebar:SetWidth(sidebarWidth)
		local sidebarBg = sidebar:CreateTexture(nil, "BACKGROUND")
		sidebarBg:SetAllPoints()
		sidebarBg:SetColorTexture(unpack(UI.PANEL))
		UI.AddLine(sidebar, "RIGHT")
		frame.sidebar = sidebar
	end

	local body = CreateFrame("Frame", nil, frame)
	body:SetPoint("TOPLEFT", sidebarWidth, -UI.TITLE_HEIGHT - 1)
	body:SetPoint("BOTTOMRIGHT", -1, 1)
	frame.body = body

	frame.baseHeight, frame.sidebarWidth = height, sidebarWidth
	if tabKey then
		title:SetText("NraKit")
		frame.tabKey = tabKey
		frame.tabStrip = { buttons = {} }
		tabWindows[tabKey] = frame
		frame:HookScript("OnShow", OnTabWindowShow)
	end

	return frame
end

------------------------------------------------------------------------------
-- The page a tab shows while its feature is off.
------------------------------------------------------------------------------

local offPage

-- What a window shows in place of its content while its feature is off: the feature's name,
-- "This feature is off.", its description, a big Turn On button and Its Settings. Fills
-- `parent`; panel:SetModule(module) fills it in. Turning the feature on is left to the window
-- (it redraws when its module's OnEnabledChanged runs); tabs get this through UI.ShowTab.
function UI.CreateOffPanel(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetAllPoints()
	panel.name = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	panel.name:SetPoint("TOP", 0, -110)
	panel.name:SetTextColor(unpack(UI.GOLD))
	panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	panel.status:SetPoint("TOP", panel.name, "BOTTOM", 0, -8)
	panel.status:SetText("This feature is off.")
	panel.description = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	panel.description:SetPoint("TOP", panel.status, "BOTTOM", 0, -24)
	panel.description:SetWidth(520)
	panel.description:SetJustifyH("CENTER")
	panel.description:SetSpacing(3)
	panel.turnOn = UI.CreateFlatButton(panel, "", 32)
	panel.turnOn:SetSelected(true)
	panel.turnOn:SetPoint("TOP", panel.description, "BOTTOM", 0, -30)
	panel.turnOn:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns:SetSetting(panel.module.key, true)
	end)
	panel.settings = UI.CreateFlatButton(panel, "Its Settings", 22)
	panel.settings:SetPoint("TOP", panel.turnOn, "BOTTOM", 0, -12)
	panel.settings:SetScript("OnClick", function()
		ns:OpenSettings(panel.module.name, panel.module.key)
	end)
	function panel:SetModule(module)
		self.module = module
		self.name:SetText(module.name)
		self.description:SetText(module.description)
		self.turnOn.text:SetText("Turn on " .. module.name)
		self.turnOn:SetWidth(self.turnOn.text:GetStringWidth() + 40)
	end
	return panel
end

local function CreateOffPage()
	-- Turning the feature on: UI.RefreshTabs then opens the real window.
	offPage = UI.CreateWindow("NraKitFeatureOffFrame", "", UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT, 0, "_off")
	offPage.panel = UI.CreateOffPanel(offPage.body)
end

function ShowOffPage(tab)
	local module = ns.modules[tab.module]
	if not module then
		return
	end
	if not offPage then
		CreateOffPage()
	end
	offPage.module = module
	offPage.tabKey = tab.key
	offPage.panel:SetModule(module)
	if offPage:IsShown() then
		RefreshTabStrip(offPage) -- from one off tab to another
	else
		offPage:Show()
	end
end

-- A sidebar entry: label on the left, a small count on the right, an optional second
-- line (button:SetSubtext). button:SetSelected(on) shows the orange marker.
function UI.CreateNavButton(parent, width, height, label)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	button.selected = button:CreateTexture(nil, "BACKGROUND")
	button.selected:SetAllPoints()
	button.selected:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.12)
	button.bar = button:CreateTexture(nil, "ARTWORK")
	button.bar:SetColorTexture(unpack(UI.ACCENT))
	button.bar:SetPoint("TOPLEFT"); button.bar:SetPoint("BOTTOMLEFT"); button.bar:SetWidth(2)
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.05)

	button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	button.text:SetPoint("LEFT", 10, 0)
	button.text:SetPoint("RIGHT", -40, 0)
	button.text:SetJustifyH("LEFT")
	button.text:SetWordWrap(false)
	button.text:SetText(label)
	button.count = button:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	button.count:SetPoint("RIGHT", -8, 0)
	button.subtext = button:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	button.subtext:SetPoint("BOTTOMLEFT", 10, 5)
	button.subtext:SetPoint("RIGHT", -8, 0)
	button.subtext:SetJustifyH("LEFT")
	button.subtext:SetWordWrap(false)

	function button:SetSubtext(text)
		self.subtext:SetText(text or "")
		self.text:ClearAllPoints()
		if text and text ~= "" then
			self.text:SetPoint("TOPLEFT", 10, -5)
			self.count:ClearAllPoints()
			self.count:SetPoint("TOPRIGHT", -8, -6)
		else
			self.text:SetPoint("LEFT", 10, 0)
			self.count:ClearAllPoints()
			self.count:SetPoint("RIGHT", -8, 0)
		end
		self.text:SetPoint("RIGHT", -40, 0)
	end

	function button:SetSelected(on, color)
		self.selected:SetShown(on)
		self.bar:SetShown(on)
		if color then
			self.text:SetTextColor(unpack(color))
		else
			self.text:SetTextColor(unpack(on and UI.GOLD or UI.TEXT))
		end
	end

	button:SetSelected(false)
	return button
end

-- A flat text button for tabs, chips and toggles; button:SetSelected(on) highlights it.
function UI.CreateFlatButton(parent, label, height)
	local button = CreateFrame("Button", nil, parent)
	button:SetHeight(height or 22)
	button.bg = button:CreateTexture(nil, "BACKGROUND")
	button.bg:SetAllPoints()
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.06)
	button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	button.text:SetPoint("CENTER")
	button.text:SetText(label)
	button:SetWidth(button.text:GetStringWidth() + 20)

	function button:SetSelected(on)
		self.isSelected = on and true or false
		if on then
			self.bg:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
			self.text:SetTextColor(unpack(UI.GOLD))
		else
			self.bg:SetColorTexture(1, 1, 1, 0.05)
			self.text:SetTextColor(unpack(UI.TEXT))
		end
	end

	button:SetSelected(false)
	return button
end

-- A small BETA badge (a feature still being tested and polished), with a tooltip saying so.
UI.BETA_COLOR = { 0.45, 0.7, 1 }
function UI.CreateBetaBadge(parent)
	local badge = CreateFrame("Frame", nil, parent)
	badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	badge.text:SetPoint("CENTER")
	badge.text:SetText("BETA")
	badge.text:SetTextColor(unpack(UI.BETA_COLOR))
	local bg = badge:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(UI.BETA_COLOR[1], UI.BETA_COLOR[2], UI.BETA_COLOR[3], 0.15)
	badge:SetSize(badge.text:GetStringWidth() + 10, 16)
	badge:EnableMouse(true)
	badge:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, "Beta", "Still being tested and improved: things may change. Problems or ideas? Tell us.")
	end)
	badge:SetScript("OnLeave", GameTooltip_Hide)
	return badge
end

-- A chip you can tick on and off among others (pick several): a checkmark before its text while
-- it's on, so it reads differently from a pick-one chip. Sizes it to fit.
function UI.SetChipChecked(button, on)
	if not button.check then
		button.check = button:CreateTexture(nil, "OVERLAY")
		button.check:SetSize(14, 14)
		button.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	end
	button:SetSelected(on)
	button.check:SetShown(on)
	button.check:ClearAllPoints()
	button.check:SetPoint("LEFT", 6, 0)
	button.text:ClearAllPoints()
	button.text:SetPoint("LEFT", 22, 0)
	button:SetWidth(button.text:GetStringWidth() + 32)
	if not on then
		button.text:SetTextColor(unpack(UI.TEXT_DIM))
	end
end

-- A flat text box in NraKit's look (dark, a hairline border), with a hint shown inside it while
-- it's empty ("An NPC or player; empty for anyone"). box:SetHint(text) changes the hint.
function UI.CreateTextBox(parent, width, hint)
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(width, 24)
	box:SetAutoFocus(false)
	box:SetFontObject("ChatFontNormal")
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(120)
	local bg = box:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.45)
	UI.AddBorder(box)
	box.hint = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	box.hint:SetPoint("LEFT", 8, 0)
	box.hint:SetPoint("RIGHT", -8, 0)
	box.hint:SetJustifyH("LEFT")
	box.hint:SetWordWrap(false)
	local function UpdateHint(self)
		self.hint:SetShown((self:GetText() or "") == "" and not self:HasFocus())
	end
	function box:SetHint(text)
		self.hint:SetText(text or "")
		UpdateHint(self)
	end
	box:HookScript("OnTextChanged", UpdateHint)
	box:HookScript("OnEditFocusGained", UpdateHint)
	box:HookScript("OnEditFocusLost", UpdateHint)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetHint(hint)
	return box
end

-- How well a name (lower case) matches what's typed (lower case): 1 starts with it, 2 a word
-- in it starts with it ("fed" in "well fed"), 3 has it anywhere; nil: doesn't.
function UI.MatchRank(name, query)
	local at = name:find(query, 1, true)
	if not at then
		return nil
	elseif at == 1 then
		return 1
	elseif name:find(" " .. query, 1, true) then
		return 2
	end
	return 3
end

local AUTOCOMPLETE_ROWS = 8

-- Suggestions under a text box as you type (from 2 letters). getItems(query) -> { { text, icon?,
-- iconCoords?, note? }, ... } (best first; only the first 8 show), footer? (a grey line under
-- them, e.g. "Searching every spell..."). Click one, or Up/Down then Enter (or Tab for the
-- first), to fill it in; Esc closes them. Returns the list; list:Refresh() shows newer
-- suggestions (ones found later). onPick(text) is optional.
function UI.AttachAutocomplete(box, getItems, onPick)
	local list = CreateFrame("Frame", nil, box)
	list:SetFrameStrata("FULLSCREEN_DIALOG")
	list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
	list:SetWidth(math.max(box:GetWidth(), 260))
	list:Hide()
	local bg = list:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.06, 0.06, 0.08, 0.98)
	UI.AddBorder(list)
	list.footer = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	list.footer:SetJustifyH("LEFT")
	list.rows, list.items, list.selected = {}, {}, nil

	local function Pick(item)
		box:SetText(item.text)
		if box.SetCursorPosition then
			box:SetCursorPosition(#item.text)
		end
		list:Hide()
		if onPick then
			onPick(item.text)
		end
	end

	local function Row(index)
		local row = list.rows[index]
		if not row then
			row = CreateFrame("Button", nil, list)
			row:SetHeight(20)
			row:SetPoint("TOPLEFT", 2, -2 - (index - 1) * 20)
			row:SetPoint("RIGHT", -2, 0)
			row.selected = row:CreateTexture(nil, "BACKGROUND")
			row.selected:SetAllPoints()
			row.selected:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.25)
			local highlight = row:CreateTexture(nil, "HIGHLIGHT")
			highlight:SetAllPoints()
			highlight:SetColorTexture(1, 1, 1, 0.08)
			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(16, 16)
			row.icon:SetPoint("LEFT", 4, 0)
			row.note = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
			row.note:SetPoint("RIGHT", -6, 0)
			row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			row.text:SetPoint("LEFT", 24, 0)
			row.text:SetPoint("RIGHT", row.note, "LEFT", -6, 0)
			row.text:SetJustifyH("LEFT")
			row.text:SetWordWrap(false)
			row:SetScript("OnClick", function(self)
				Pick(self.item)
			end)
			list.rows[index] = row
		end
		return row
	end

	function list:Refresh()
		local query = strtrim(box:GetText() or ""):lower()
		local items, footer
		if #query >= 2 and box:HasFocus() then
			items, footer = getItems(query)
		end
		items = items or {}
		-- Nothing worth showing: just what's typed already.
		if #items == 0 or (#items == 1 and items[1].text:lower() == query and not footer) then
			self:Hide()
			return
		end
		self.items = items
		local count = math.min(#items, AUTOCOMPLETE_ROWS)
		if self.selected and self.selected > count then
			self.selected = nil
		end
		for index, row in ipairs(self.rows) do
			row:SetShown(index <= count)
		end
		for index = 1, count do
			local row, item = Row(index), items[index]
			row.item = item
			row.text:SetText(item.text)
			row.note:SetText(item.note or "")
			row.icon:SetTexture(item.icon)
			row.icon:SetShown(item.icon ~= nil)
			if item.iconCoords then
				row.icon:SetTexCoord(unpack(item.iconCoords))
			else
				row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			end
			row.selected:SetShown(index == self.selected)
		end
		local height = count * 20 + 4
		self.footer:SetShown(footer ~= nil)
		if footer then
			self.footer:SetText(footer)
			self.footer:ClearAllPoints()
			self.footer:SetPoint("TOPLEFT", 8, -height - 2)
			height = height + 18
		end
		self:SetHeight(height)
		self:Show()
	end

	local function Move(step)
		local count = math.min(#list.items, AUTOCOMPLETE_ROWS)
		if not list:IsShown() or count == 0 then
			return
		end
		list.selected = ((list.selected or (step > 0 and 0 or count + 1)) + step - 1) % count + 1
		list:Refresh()
	end

	box:HookScript("OnTextChanged", function(_, userInput)
		if userInput then
			list.selected = nil
			list:Refresh()
		end
	end)
	box:HookScript("OnArrowPressed", function(_, key)
		Move(key == "UP" and -1 or key == "DOWN" and 1 or 0)
	end)
	box:HookScript("OnTabPressed", function()
		if list:IsShown() then
			Pick(list.items[list.selected or 1])
		end
	end)
	-- Enter takes the suggestion picked with the arrows, then does what the box does (before:
	-- the box's own Enter usually clears its focus, which closes the list).
	local onEnter = box:GetScript("OnEnterPressed")
	box:SetScript("OnEnterPressed", function(self, ...)
		if list:IsShown() and list.selected then
			Pick(list.items[list.selected])
		end
		list:Hide()
		if onEnter then
			onEnter(self, ...)
		end
	end)
	box:HookScript("OnEscapePressed", function()
		list:Hide()
	end)
	-- Clicking a suggestion takes the focus first: keep the list for that click.
	box:HookScript("OnEditFocusLost", function()
		if not list:IsMouseOver() then
			list:Hide()
		end
	end)
	box:HookScript("OnHide", function()
		list:Hide()
	end)
	return list
end

-- Puts an icon before a flat button's text (a chip or tab with a picture), and sizes the
-- button to fit both. Call again to change the icon or text.
function UI.SetButtonIcon(button, texture, text, size)
	size = size or 14
	if not button.icon then
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		button.text:ClearAllPoints()
	end
	button.icon:SetSize(size, size)
	button.icon:ClearAllPoints()
	button.icon:SetPoint("LEFT", 8, 0)
	button.icon:SetTexture(texture)
	button.text:ClearAllPoints()
	button.text:SetPoint("LEFT", button.icon, "RIGHT", 5, 0)
	if text then
		button.text:SetText(text)
	end
	button:SetWidth(button.text:GetStringWidth() + size + 23)
end

-- Fading a frame in or out (e.g. hiding in combat), quickly.
UI.FADE_SECONDS = 0.25
local fading = {} -- frame -> { from, to, start, hide }
local fader = CreateFrame("Frame")
fader:Hide()
fader:SetScript("OnUpdate", function(self)
	local now = GetTime()
	for frame, fade in pairs(fading) do
		local progress = math.min(1, (now - fade.start) / UI.FADE_SECONDS)
		frame:SetAlpha(fade.from + (fade.to - fade.from) * progress)
		if progress >= 1 then
			fading[frame] = nil
			if fade.hide then
				frame:Hide()
			end
		end
	end
	if not next(fading) then
		self:Hide()
	end
end)

local function StartFade(frame, to, hide)
	fading[frame] = { from = frame:GetAlpha(), to = to, start = GetTime(), hide = hide }
	fader:Show()
end

-- Shows a frame (from see-through, if it was hidden) and fades it to `alpha`.
function UI.FadeIn(frame, alpha)
	if not frame:IsShown() then
		frame:SetAlpha(0)
		frame:Show()
	end
	StartFade(frame, alpha or 1, false)
end

-- Fades a frame out, then hides it.
function UI.FadeOut(frame)
	if frame:IsShown() and not (fading[frame] and fading[frame].hide) then
		StartFade(frame, 0, true)
	end
end

function UI.IsFading(frame)
	return fading[frame] ~= nil
end

function UI.IsFadingOut(frame)
	return fading[frame] ~= nil and fading[frame].hide
end

function UI.StopFade(frame)
	fading[frame] = nil
end

-- A dropdown: a flat button showing the choice, opening a menu of them.
-- options = { get = fn() -> value, set = fn(value), choices = { { value, label }, ... } or a
-- function returning them, width = number }.
function UI.CreateChoiceSelect(parent, options)
	local button = UI.CreateFlatButton(parent, "", 22)
	button:SetWidth(options.width or 200)
	button.text:ClearAllPoints()
	button.text:SetPoint("LEFT", 8, 0)
	button.text:SetPoint("RIGHT", -20, 0)
	button.text:SetJustifyH("LEFT")
	button.text:SetWordWrap(false)
	local arrow = button:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
	arrow:SetSize(14, 14)
	arrow:SetPoint("RIGHT", -4, -3)

	local function Choices()
		return type(options.choices) == "function" and options.choices() or options.choices
	end
	local function Set(value)
		options.set(value)
		button:Refresh()
	end
	button:SetScript("OnClick", function(self)
		local current = options.get()
		MenuUtil.CreateContextMenu(self, function(_, root)
			for _, choice in ipairs(Choices()) do
				root:CreateRadio(choice[2], function(value)
					return value == current
				end, Set, choice[1])
			end
		end)
	end)

	function button:Refresh()
		local value = options.get()
		local label = value
		for _, choice in ipairs(Choices()) do
			if choice[1] == value then
				label = choice[2]
			end
		end
		self.text:SetText(label or "")
	end

	local SetButtonEnabled = button.SetEnabled
	function button:SetEnabled(enabled)
		SetButtonEnabled(self, enabled)
		self.text:SetTextColor(unpack(enabled and UI.TEXT or UI.TEXT_DIM))
	end

	button:Refresh()
	return button
end

-- A "?" toggle for a window's how-to (what an empty list says), so it can be read again once
-- the list has something in it. onToggle(open) redraws; button.open is the state.
function UI.CreateHelpButton(parent, title, onToggle)
	local button = UI.CreateFlatButton(parent, "?", 22)
	button:SetWidth(22)
	button.open = false
	button:SetScript("OnClick", function(self)
		self.open = not self.open
		self:SetSelected(self.open)
		PlaySound(self.open and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		onToggle(self.open)
	end)
	button:SetScript("OnEnter", function(self)
		UI.ShowTooltip(self, title, self.open and "Click to hide it." or "Click to show how, with examples.")
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	function button:SetOpen(open)
		self.open = open
		self:SetSelected(open)
	end
	return button
end

-- Thin dark notches at 25%, 50% and 75% of a progress bar (kept in place as it resizes).
function UI.AddMilestoneTicks(bar)
	local ticks = {}
	for index, fraction in ipairs({ 0.25, 0.5, 0.75 }) do
		local tick = bar:CreateTexture(nil, "OVERLAY")
		tick:SetColorTexture(0.04, 0.04, 0.06, 0.9)
		tick:SetWidth(1)
		tick.fraction = fraction
		ticks[index] = tick
	end
	local function Place(self, width)
		for _, tick in ipairs(ticks) do
			tick:ClearAllPoints()
			tick:SetPoint("TOP", self, "TOPLEFT", (width or self:GetWidth()) * tick.fraction, 0)
			tick:SetPoint("BOTTOM", self, "BOTTOMLEFT", (width or self:GetWidth()) * tick.fraction, 0)
		end
	end
	bar:HookScript("OnSizeChanged", Place)
	Place(bar)
	bar.ticks = ticks
end

-- A search box; onChange(text) gets the trimmed, lower-case text.
function UI.CreateSearchBox(parent, width, onChange)
	local box = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate")
	box:SetSize(width, 22)
	local last = ""
	box:HookScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or ""):lower()
		if text ~= last then
			last = text
			onChange(text)
		end
	end)
	return box
end

-- A mouse-wheel scroll area with a thin position marker on the right (only when there's
-- something to scroll; scroll.ShowMarker = function() -> bool can hide it more, then call
-- scroll:UpdateThumb()). Returns the ScrollFrame; scroll.content is the child to fill,
-- scroll:SetScroll(y) scrolls. scroll.markerOffset: the marker's distance from its right edge
-- (default 5, outside it).
function UI.CreateScrollArea(parent)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(1, 1)
	scroll:SetScrollChild(content)
	scroll.content = content

	local thumb = parent:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(1, 1, 1, 0.2)
	thumb:SetWidth(3)
	scroll.thumb = thumb

	function scroll:UpdateThumb()
		local range = self:GetVerticalScrollRange()
		local visible = self:GetHeight()
		-- Less than a pixel is rounding, not something to scroll.
		if range < 1 or (self.ShowMarker and not self:ShowMarker()) then
			thumb:Hide()
			return
		end
		local track = visible - 8
		local thumbHeight = math.max(24, track * visible / (visible + range))
		local offset = (track - thumbHeight) * self:GetVerticalScroll() / range
		thumb:SetHeight(thumbHeight)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOPLEFT", self, "TOPRIGHT", self.markerOffset or 5, -4 - offset)
		thumb:Show()
	end

	function scroll:SetScroll(value)
		local range = self:GetVerticalScrollRange()
		self:SetVerticalScroll(math.min(math.max(value, 0), math.max(range, 0)))
		self:UpdateThumb()
	end

	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		self:SetScroll(self:GetVerticalScroll() - delta * 60)
	end)
	scroll:SetScript("OnScrollRangeChanged", function(self)
		self:UpdateThumb()
	end)
	return scroll
end

---------------------------------------------------------------------------
-- Pages: a long list a page at a time, and where you were in it
---------------------------------------------------------------------------

-- A pager for a footer: [ < ] [ 1 ] ... [ 4 ] [ 5 ] [ 6 ] ... [ 28 ] [ > ] (the first, the ones
-- around this one, the last). < and > stay put: the numbers sit in fixed slots between them,
-- wide enough for four digits. It also remembers where you were in each list you name, so
-- leaving one (another tab, mode or filter) and coming back opens on the same page and scroll,
-- with nothing kept but the page number: the list is searched again.
--
--   local pager = UI.CreatePager(footer, pageSize, function() Render() end) -- a page clicked
--   pager:Open("spells")                     -- showing this list (again): back where you were
--   local rows = pager:Slice(all, key)       -- this page's part; key says which list it is
--   ... draw rows ...
--   pager:Update(#all, scroll)               -- the buttons (hidden on one page), the scroll
--   pager:Leave(scroll)                      -- leaving it: remember the scroll
--   pager:Reset()                            -- what's listed changed: page 1
local PAGE_SLOTS = 9 -- 1, ..., 4 5 6 7 8, ..., 28
local SLOT_WIDTH, ARROW_WIDTH, SLOT_GAP = 34, 24, 2

local Pager = {}
Pager.__index = Pager

function UI.CreatePager(parent, pageSize, onPage)
	local pager = setmetatable({ size = pageSize, page = 1, places = {}, slots = {} }, Pager)
	pager.frame = CreateFrame("Frame", nil, parent)
	pager.frame:SetSize(ARROW_WIDTH * 2 + PAGE_SLOTS * (SLOT_WIDTH + SLOT_GAP) + SLOT_GAP, 20)
	pager.frame:Hide()
	local function Button(label, width)
		local button = UI.CreateFlatButton(pager.frame, label, 20)
		button:SetWidth(width)
		button:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			pager.page = self.target
			pager.toTop = true
			onPage(pager.page)
		end)
		return button
	end
	pager.prev = Button("<", ARROW_WIDTH)
	pager.prev:SetPoint("LEFT", pager.frame, "LEFT")
	pager.next = Button(">", ARROW_WIDTH)
	pager.next:SetPoint("RIGHT", pager.frame, "RIGHT")
	for slot = 1, PAGE_SLOTS do
		local button = Button("", SLOT_WIDTH)
		button:SetPoint("LEFT", pager.frame, "LEFT", ARROW_WIDTH + SLOT_GAP + (slot - 1) * (SLOT_WIDTH + SLOT_GAP), 0)
		button.gap = pager.frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		button.gap:SetPoint("CENTER", button)
		button.gap:SetText("...")
		pager.slots[slot] = button
	end
	return pager
end

-- Showing the list called `name` (again): page 1 unless its last place is for the same list
-- (the key Slice is given next), then that page and scroll.
function Pager:Open(name)
	self.name, self.page, self.toTop = name, 1, true
	self.restoring = self.places[name]
end

-- What's listed changed (a search, a filter): page 1, at the top.
function Pager:Reset()
	self.page, self.toTop, self.restoring = 1, true, nil
end

-- This page's part of all (clamping the page to the last one). key names the list (its search,
-- filter and sort): a place is only restored onto the same list.
function Pager:Slice(all, key)
	if #all == 0 then
		return {} -- nothing (yet: it may be loading): keep the place to go back to
	end
	local restoring = self.restoring
	if restoring then
		self.restoring = nil
		if restoring.key == key then
			self.page, self.restoreScroll = restoring.page, restoring.scroll
		end
	end
	local pages = math.max(1, math.ceil(#all / self.size))
	self.page = math.max(1, math.min(self.page, pages))
	if self.name then
		local place = self.places[self.name] or {}
		self.places[self.name] = place
		place.key, place.page = key, self.page
	end
	local slice = {}
	for index = (self.page - 1) * self.size + 1, math.min(self.page * self.size, #all) do
		table.insert(slice, all[index])
	end
	return slice
end

-- The index of this page's first row (for "101-200 of 2,345").
function Pager:First()
	return (self.page - 1) * self.size + 1
end

-- Leaving the list: remembers how far down it you'd scrolled.
function Pager:Leave(scroll)
	local place = self.name and self.places[self.name]
	if place and scroll then
		place.scroll = scroll:GetVerticalScroll()
	end
end

local function PageNumbers(page, pages)
	local numbers, last = {}, 0
	for number = 1, pages do
		if number == 1 or number == pages or math.abs(number - page) <= 2 then
			if number > last + 1 then
				table.insert(numbers, false) -- a gap: "..."
			end
			table.insert(numbers, number)
			last = number
		end
	end
	return numbers
end

-- Draws the buttons for total rows (hidden while they fit on one page) and puts scroll (a
-- UI.CreateScrollArea) where it belongs: the top of a new page, or where you were. Returns the
-- number of pages.
function Pager:Update(total, scroll)
	local page, pages = self.page, math.max(1, math.ceil(total / self.size))
	if scroll then
		if self.restoreScroll then
			scroll:SetScroll(self.restoreScroll)
		elseif self.toTop then
			scroll:SetScroll(0)
		else
			scroll:SetScroll(scroll:GetVerticalScroll())
		end
	end
	self.restoreScroll, self.toTop = nil, false
	self.frame:SetShown(pages > 1)
	if pages <= 1 then
		return pages
	end
	self.prev.target, self.next.target = math.max(1, page - 1), math.min(pages, page + 1)
	self.prev:SetEnabled(page > 1)
	self.prev:SetAlpha(page > 1 and 1 or 0.4)
	self.next:SetEnabled(page < pages)
	self.next:SetAlpha(page < pages and 1 or 0.4)
	local numbers = PageNumbers(page, pages)
	for slot, button in ipairs(self.slots) do
		local number = numbers[slot]
		button.gap:SetShown(number == false)
		if number then
			button.text:SetText(tostring(number))
			button.target = number
			button:SetSelected(number == page)
			button:Show()
		else
			button:Hide()
		end
	end
	return pages
end
