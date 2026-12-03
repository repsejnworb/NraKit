local addonName, ns = ...

-- NraKit's own settings window (/nra), next to Blizzard's Options > AddOns page.
--
-- Left: a search box, "What's New" (with a dot while there's something you haven't
-- seen), "All features" and one entry per section (with enabled/total counts), with its
-- subsections indented under it (e.g. Classes > Warrior: just that one's features, options open). Right: a
-- card per feature with its on/off switch and description; a card's options open inline
-- under it. What's New lists Changelog.lua by version, with an on/off switch and a
-- Settings link next to each new feature. Everything is built from the module definitions and
-- changed through ns:SetSetting, so it stays in step with the Blizzard page.
--
-- The look matches the Campfire Timer bar: dark flat panel, hairline borders, orange accent.

local UI = ns.UI
local WIDTH, HEIGHT = UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT
local SIDEBAR_WIDTH = 190
local PAD = UI.PAD
local CARD_GAP = 8
local INDENT = 20

local EDGE, PANEL, ACCENT = UI.EDGE, UI.PANEL, UI.ACCENT
local NAME_ON, NAME_OFF = UI.GOLD, UI.GREY
local TEXT, TEXT_DIM = UI.TEXT, UI.TEXT_DIM

local frame, content, scrollFrame, searchBox, enabledOnlyCheck, whatsNewButton, profilesButton
local navButtons = {}
local selectedSection -- nil = all features
local selectedSubsection -- within selectedSection; nil = the whole section
local SUBSECTION_INDENT = 14
local showWhatsNew = false
local showProfiles = false -- the Profiles page
local unseenEntries = {} -- changelog entries new to you, marked until the window closes
local openVersions = {} -- version -> true/false once you've opened or closed it
local query = ""
local expanded = {} -- module key -> true
local focusKey -- a feature to scroll to on the next Render (OpenSettings: its card, not the first match)
local newModules = {} -- module key -> true for features added since the window was last opened
local pool = UI.CreatePool()

------------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------------

local ShowTooltip = UI.ShowTooltip

local function IsOn(key)
	return NraKitDB[key] == true
end

-- Whether an option can be changed: its module is on, every parent option is on, and
-- the module it needs (option.requires) is on.
local function IsOptionActive(module, option, byKey)
	if not IsOn(module.key) or (option.requires and not IsOn(option.requires))
		or (option.disabledBy and IsOn(option.disabledBy)) or (option.disabledWhen and option.disabledWhen()) then
		return false
	end
	local parent = option.parent and byKey[option.parent]
	while parent do
		if not IsOn(parent.key) then
			return false
		end
		parent = parent.parent and byKey[parent.parent]
	end
	return true
end

local function OptionDepth(option, byKey)
	local depth, parent = 0, option.parent and byKey[option.parent]
	while parent do
		depth = depth + 1
		parent = parent.parent and byKey[parent.parent]
	end
	return depth
end

local function Matches(text)
	return text and text:lower():find(query, 1, true) ~= nil
end

-- "module" if the feature itself matches the search, "options" if only an option does.
local function MatchModule(module, section)
	if query == "" then
		return "module"
	end
	if Matches(module.name) or Matches(module.description) or Matches(section) then
		return "module"
	end
	for _, option in ipairs(module.options or {}) do
		if Matches(option.name) or Matches(option.description) or Matches(option.header) then
			return "options"
		end
	end
end

------------------------------------------------------------------------------
-- Widget pools: everything in the scroll area is rebuilt on each Render()
------------------------------------------------------------------------------

local function Acquire(kind, create)
	return pool:Acquire(kind, create)
end

local Render

local function AcquireText(font)
	local text = Acquire("text:" .. font, function()
		local fs = content:CreateFontString(nil, "OVERLAY", font)
		fs:SetJustifyH("LEFT")
		fs:SetJustifyV("TOP")
		return fs
	end)
	text:SetWidth(0)
	text:SetWordWrap(true)
	text:SetSpacing(0)
	text:SetTextColor(1, 1, 1)
	return text
end

local function AcquireTexture()
	local texture = Acquire("texture", function()
		return content:CreateTexture(nil, "BACKGROUND")
	end)
	return texture
end

-- Checkboxes are pooled: the click area each use widens over its label is reset here, or a
-- reused one could cover whatever is next to it (it covered What's New's Settings buttons).
local function AcquireCheck()
	local check = Acquire("check", function()
		local check = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
		check:SetFrameLevel(content:GetFrameLevel() + 3)
		check:SetScript("OnClick", function(self)
			PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
			if ns.settings[self.settingKey] then
				ns:SetSetting(self.settingKey, self:GetChecked() and true or false)
			else
				-- Not a module option (e.g. What's New's chat line): just saved.
				NraKitDB[self.settingKey] = self:GetChecked() and true or false
			end
			Render()
		end)
		check:SetScript("OnEnter", function(self)
			ShowTooltip(self, self.tooltipTitle, self.tooltipText)
		end)
		check:SetScript("OnLeave", GameTooltip_Hide)
		return check
	end)
	check:SetHitRectInsets(0, 0, 0, 0)
	return check
end

local function AcquireSlider()
	return Acquire("slider", function()
		local slider = CreateFrame("Frame", nil, content, "MinimalSliderWithSteppersTemplate")
		slider:SetFrameLevel(content:GetFrameLevel() + 3)
		slider:SetSize(250, 30)
		slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
			local option = slider.option
			if not option then
				return
			end
			value = option.min + math.floor((value - option.min) / option.step + 0.5) * option.step
			if NraKitDB[option.key] ~= value then
				ns:SetSetting(option.key, value)
			end
		end, slider)
		slider:SetScript("OnEnter", function(self)
			ShowTooltip(self, self.option and self.option.name, self.option and self.option.description)
		end)
		slider:SetScript("OnLeave", GameTooltip_Hide)
		return slider
	end)
end

local function AcquireButton()
	return Acquire("button", function()
		local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
		button:SetFrameLevel(content:GetFrameLevel() + 3)
		button:SetHeight(22)
		button:SetScript("OnEnter", function(self)
			ShowTooltip(self, self:GetText(), self.tooltipText)
		end)
		button:SetScript("OnLeave", GameTooltip_Hide)
		return button
	end)
end

-- A feature's Preview (its on-screen message with made-up content), at the top right of its card.
local function AcquirePreviewButton()
	local button = Acquire("preview", function()
		local made = UI.CreateFlatButton(content, "Preview", 20)
		made:SetWidth(made.text:GetStringWidth() + 20)
		made:SetFrameLevel(content:GetFrameLevel() + 3)
		made:SetScript("OnClick", function(self)
			if self.preview then
				self.preview.show()
			end
		end)
		made:SetScript("OnEnter", function(self)
			ShowTooltip(self, "Preview", (self.preview and self.preview.description or "")
				.. ". Made-up content, whether the feature is on or off.")
		end)
		made:SetScript("OnLeave", GameTooltip_Hide)
		return made
	end)
	button:ClearAllPoints()
	return button
end

-- Invisible button over a card's top row: click to open or close its options.
local function AcquireCardHeader()
	return Acquire("cardHeader", function()
		local header = CreateFrame("Button", nil, content)
		header:SetFrameLevel(content:GetFrameLevel() + 1)
		header.highlight = header:CreateTexture(nil, "HIGHLIGHT")
		header.highlight:SetAllPoints()
		header.highlight:SetColorTexture(1, 1, 1, 0.03)
		header.toggle = header:CreateTexture(nil, "ARTWORK")
		header.toggle:SetSize(14, 14)
		header.toggle:SetPoint("TOPRIGHT", -10, -12)
		header.label = header:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		header.label:SetPoint("RIGHT", header.toggle, "LEFT", -4, 0)
		header:SetScript("OnClick", function(self)
			if self.moduleKey then
				expanded[self.moduleKey] = not expanded[self.moduleKey] or nil
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				Render()
			end
		end)
		return header
	end)
end

------------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------------

-- Lays out one option row at (x, y); returns the new y.
-- A BETA badge (a feature still being tested), with its tooltip.
local function AcquireBetaBadge()
	local badge = Acquire("beta", function()
		local made = UI.CreateBetaBadge(content)
		made:SetFrameLevel(content:GetFrameLevel() + 3)
		return made
	end)
	badge:ClearAllPoints()
	return badge
end

-- NOT IN USE: a feature that's on but steps aside for another (module:InactiveReason()).
local INACTIVE_COLOR = { 1, 0.6, 0.2 }
local function AcquireNotInUseBadge()
	local badge = Acquire("notInUse", function()
		local made = CreateFrame("Frame", nil, content)
		made.text = made:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		made.text:SetPoint("CENTER")
		made.text:SetText("NOT IN USE")
		made.text:SetTextColor(unpack(INACTIVE_COLOR))
		local bg = made:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(INACTIVE_COLOR[1], INACTIVE_COLOR[2], INACTIVE_COLOR[3], 0.15)
		made:SetSize(made.text:GetStringWidth() + 10, 16)
		made:SetFrameLevel(content:GetFrameLevel() + 3)
		made:EnableMouse(true)
		made:SetScript("OnEnter", function(self)
			ShowTooltip(self, "Not in Use", self.reason)
		end)
		made:SetScript("OnLeave", GameTooltip_Hide)
		return made
	end)
	badge:ClearAllPoints()
	return badge
end

-- Its notice at the top of the options: why, and (optionally) a button to where it's decided.
local function AcquireInactiveNotice()
	return Acquire("inactiveNotice", function()
		local notice = CreateFrame("Frame", nil, content)
		notice:SetFrameLevel(content:GetFrameLevel() + 2)
		local bg = notice:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(INACTIVE_COLOR[1], INACTIVE_COLOR[2], INACTIVE_COLOR[3], 0.12)
		local bar = notice:CreateTexture(nil, "ARTWORK")
		bar:SetPoint("TOPLEFT")
		bar:SetPoint("BOTTOMLEFT")
		bar:SetWidth(3)
		bar:SetColorTexture(INACTIVE_COLOR[1], INACTIVE_COLOR[2], INACTIVE_COLOR[3], 0.9)
		notice.icon = notice:CreateTexture(nil, "ARTWORK")
		notice.icon:SetSize(16, 16)
		notice.icon:SetPoint("TOPLEFT", 10, -8)
		notice.icon:SetTexture("Interface\\FriendsFrame\\InformationIcon")
		notice.text = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		notice.text:SetPoint("TOPLEFT", 32, -9)
		notice.text:SetJustifyH("LEFT")
		notice.text:SetSpacing(2)
		notice.button = UI.CreateFlatButton(notice, "", 22)
		notice.button:SetPoint("TOPLEFT", notice.text, "BOTTOMLEFT", 0, -8)
		return notice
	end)
end

local customShown = {} -- modules' own frames drawn this time (option type "custom")

local function AddOption(module, option, byKey, x, y, width)
	local active = IsOptionActive(module, option, byKey)
	x = x + OptionDepth(option, byKey) * INDENT

	if option.header then
		local header = AcquireText("GameFontNormalSmall")
		header:SetText(option.header:upper())
		header:SetTextColor(unpack(option.headerColor or ACCENT))
		header:SetPoint("TOPLEFT", content, "TOPLEFT", x - OptionDepth(option, byKey) * INDENT, y - 6)
		y = y - 22
	end

	-- A frame of the module's own (Alerts' live preview): made once, placed and redrawn here.
	if option.type == "custom" then
		option.frame = option.frame or option.Create(content)
		local custom = option.frame
		custom:SetFrameLevel(content:GetFrameLevel() + 2)
		custom:ClearAllPoints()
		custom:SetPoint("TOPLEFT", content, "TOPLEFT", x + 4, y - 4)
		custom:SetWidth(math.min(width - 8, option.width or width))
		custom:Show()
		customShown[custom] = true
		custom:Refresh()
		return y - (option.height or custom:GetHeight()) - 12
	end

	if option.type == "choice" then
		local label = AcquireText("GameFontHighlight")
		label:SetText(option.name)
		label:SetWidth(200)
		label:SetWordWrap(false)
		label:SetTextColor(unpack(active and TEXT or TEXT_DIM))
		label:SetPoint("TOPLEFT", content, "TOPLEFT", x + 4, y - 7)

		local select = Acquire("choice", function()
			local widget
			widget = UI.CreateChoiceSelect(content, {
				width = 238,
				get = function()
					return widget and widget.option and NraKitDB[widget.option.key]
				end,
				set = function(value)
					ns:SetSetting(widget.option.key, value)
				end,
				choices = function()
					local choices = widget and widget.option and widget.option.choices or {}
					return type(choices) == "function" and choices() or choices
				end,
			})
			widget:SetFrameLevel(content:GetFrameLevel() + 3)
			widget:SetScript("OnEnter", function(self)
				ShowTooltip(self, self.option and self.option.name, self.option and self.option.description)
			end)
			widget:SetScript("OnLeave", GameTooltip_Hide)
			return widget
		end)
		select.option = option
		select:Refresh()
		select:SetEnabled(active)
		select:SetPoint("TOPLEFT", content, "TOPLEFT", math.min(x + 210, x + width - 300), y - 2)
		return y - 30
	end

	if option.type == "sound" then
		local label = AcquireText("GameFontHighlight")
		label:SetText(option.name)
		label:SetWidth(200)
		label:SetWordWrap(false)
		label:SetTextColor(unpack(active and TEXT or TEXT_DIM))
		label:SetPoint("TOPLEFT", content, "TOPLEFT", x + 4, y - 7)

		local select = Acquire("sound", function()
			local widget
			widget = UI.CreateSoundSelect(content, {
				width = 190,
				get = function()
					-- Also called while the widget is being created, before it has a key.
					return widget and widget.optionKey and NraKitDB[widget.optionKey]
				end,
				set = function(value)
					ns:SetSetting(widget.optionKey, value)
				end,
			})
			widget:SetFrameLevel(content:GetFrameLevel() + 3)
			return widget
		end)
		select.optionKey = option.key
		select:Refresh()
		select:SetEnabled(active)
		select:SetPoint("TOPLEFT", content, "TOPLEFT", math.min(x + 210, x + width - 300), y - 2)
		return y - 30
	end

	if option.type == "number" then
		local label = AcquireText("GameFontHighlight")
		label:SetText(option.name)
		label:SetWidth(200)
		label:SetWordWrap(false)
		label:SetTextColor(unpack(active and TEXT or TEXT_DIM))
		label:SetPoint("TOPLEFT", content, "TOPLEFT", x + 4, y - 9)

		local slider = AcquireSlider()
		slider.option = nil -- no saving while Init sets the value
		local steps = math.max(1, math.floor((option.max - option.min) / option.step + 0.5))
		slider:Init(NraKitDB[option.key] or option.default, option.min, option.max, steps, {
			[MinimalSliderWithSteppersMixin.Label.Right] = function(value)
				return ns:FormatOptionValue(option, value)
			end,
		})
		slider:SetEnabled(active)
		slider.option = option
		slider:SetPoint("TOPLEFT", content, "TOPLEFT", math.min(x + 210, x + width - 300), y)
		return y - 32
	end

	local check = AcquireCheck()
	check:SetSize(22, 22)
	check:SetPoint("TOPLEFT", content, "TOPLEFT", x, y - 1)
	check:SetChecked(IsOn(option.key))
	check:SetEnabled(active)
	check.settingKey = option.key
	check.tooltipTitle, check.tooltipText = option.name, option.description

	local label = AcquireText("GameFontHighlight")
	label:SetText(option.name)
	label:SetWordWrap(false)
	label:SetTextColor(unpack(active and TEXT or TEXT_DIM))
	label:SetPoint("LEFT", check, "RIGHT", 4, 1)
	check:SetHitRectInsets(0, -(label:GetStringWidth() + 8), 0, 0)
	return y - 26
end

-- Lays out one feature card at y; returns the new y.
local function AddCard(module, x, y, width, forceOpen)
	local top = y
	local enabled = IsOn(module.key)
	local hasOptions = (module.options and #module.options > 0) or ns.optionsButtons[module.key]
	local open = hasOptions and (expanded[module.key] or forceOpen)

	local name = AcquireText("GameFontNormal")
	name:SetText(module.name)
	name:SetWordWrap(false)
	name:SetTextColor(unpack(enabled and NAME_ON or NAME_OFF))
	name:SetPoint("TOPLEFT", content, "TOPLEFT", x + 40, y - 14)
	-- Always on (Alerts): no switch.
	if not module.alwaysOn then
		local check = AcquireCheck()
		check:SetSize(26, 26)
		check:SetPoint("TOPLEFT", content, "TOPLEFT", x + 8, y - 8)
		check:SetChecked(enabled)
		check:SetEnabled(true)
		check.settingKey = module.key
		check.tooltipTitle, check.tooltipText = nil, nil
		check:SetHitRectInsets(0, -(name:GetStringWidth() + 10), 0, 0)
	end

	local after = name
	if newModules[module.key] then
		local badge = AcquireText("GameFontNormalSmall")
		badge:SetText("NEW")
		badge:SetTextColor(unpack(ACCENT))
		badge:SetPoint("LEFT", name, "RIGHT", 6, 0)
		after = badge
	end
	if module.stage == "beta" then
		local beta = AcquireBetaBadge()
		beta:SetPoint("LEFT", after, "RIGHT", 6, 0)
		after = beta
	end
	local inactive = enabled and module.InactiveReason and module:InactiveReason()
	if inactive then
		local badge = AcquireNotInUseBadge()
		badge.reason = inactive
		badge:SetPoint("LEFT", after, "RIGHT", 6, 0)
	end

	local preview = ns:PreviewFor(module.key)
	if preview then
		local button = AcquirePreviewButton()
		button.preview = preview
		button:SetPoint("TOPRIGHT", content, "TOPLEFT", x + width - (hasOptions and 80 or 10), y - 8)
	end

	local description = AcquireText("GameFontHighlightSmall")
	description:SetWidth(width - 40 - 16)
	description:SetText(module.description or "")
	description:SetTextColor(unpack(enabled and TEXT or TEXT_DIM))
	description:SetPoint("TOPLEFT", content, "TOPLEFT", x + 40, y - 32)
	y = y - 32 - description:GetStringHeight() - 10

	if hasOptions then
		local header = AcquireCardHeader()
		header.moduleKey = module.key
		header:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		header:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + width, y)
		header.toggle:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
		header.label:SetText("Options")
	end

	if open then
		local divider = AcquireTexture()
		divider:SetDrawLayer("BORDER")
		divider:SetColorTexture(unpack(EDGE))
		divider:SetHeight(1)
		divider:SetPoint("TOPLEFT", content, "TOPLEFT", x + 40, y + 2)
		divider:SetPoint("TOPRIGHT", content, "TOPLEFT", x + width - 12, y + 2)
		y = y - 6

		if inactive then
			local notice = AcquireInactiveNotice()
			notice:SetPoint("TOPLEFT", content, "TOPLEFT", x + 40, y - 4)
			notice:SetWidth(width - 52)
			notice.text:SetWidth(width - 52 - 44)
			notice.text:SetText(inactive)
			local action = module.inactiveButton
			notice.button:SetShown(action ~= nil)
			local height = notice.text:GetStringHeight() + 18
			if action then
				notice.button.text:SetText(action.label)
				notice.button:SetWidth(notice.button.text:GetStringWidth() + 24)
				notice.button:SetScript("OnClick", action.onClick)
				height = height + 30
			end
			notice:SetHeight(height)
			y = y - height - 10
		end
		local byKey = {}
		for _, option in ipairs(module.options or {}) do
			byKey[option.key] = option
		end
		for _, option in ipairs(module.options or {}) do
			y = AddOption(module, option, byKey, x + 40, y, width - 52)
		end
		for _, info in ipairs(ns.optionsButtons[module.key] or {}) do
			local button = AcquireButton()
			button:SetText(info.label)
			button:SetWidth(button:GetTextWidth() + 30)
			button.tooltipText = info.description
			button:SetPoint("TOPLEFT", content, "TOPLEFT", x + 40, y - 6)
			button:SetScript("OnClick", function()
				if not info.keepOpen then
					frame:Hide()
				end
				info.onClick()
			end)
			y = y - 34
		end
		y = y - 6
	end

	local background = AcquireTexture()
	background:SetDrawLayer("BACKGROUND")
	background:SetColorTexture(unpack(PANEL))
	background:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
	background:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + width, y)
	return y - CARD_GAP
end

------------------------------------------------------------------------------
-- What's New
------------------------------------------------------------------------------

local KINDS = { { "new", "New" }, { "improved", "Improved" }, { "fixed", "Fixed" } }
local CONTROLS_WIDTH = 150
local SUMMARY_NAMES = 3

-- Remembers what's new to you (to mark it while the window is open), then counts it as seen.
local function EnterWhatsNew()
	if not next(unseenEntries) then
		local entries = ns.whatsNew.Entries()
		for index = 1, ns.whatsNew.UnseenCount() do
			unseenEntries[entries[index]] = true
		end
	end
	ns.whatsNew.MarkSeen()
end

-- "2026-11-18" -> "18 Nov 2026"
local function FormatDate(text)
	local year, month, day = (text or ""):match("^(%d+)-(%d+)-(%d+)$")
	if not year then
		return text or ""
	end
	return date("%d %b %Y", time({ year = tonumber(year), month = tonumber(month), day = tonumber(day), hour = 12 }))
end

-- Entries grouped by version, newest first: { version, date, entries }.
local function Releases()
	local releases = {}
	for _, entry in ipairs(ns.whatsNew.Entries()) do
		local last = releases[#releases]
		if not last or last.version ~= entry.version then
			last = { version = entry.version, date = entry.date, entries = {} }
			table.insert(releases, last)
		end
		table.insert(last.entries, entry)
	end
	return releases
end

-- One line for a closed version: its new features, and how many changes in all.
local function ReleaseSummary(release)
	local names = {}
	for _, entry in ipairs(release.entries) do
		local module = entry.kind == "new" and entry.module and ns.modules[entry.module]
		if module then
			table.insert(names, module.name)
		end
	end
	local count = #release.entries
	local changes = count == 1 and "1 change" or (count .. " changes")
	if #names == 0 then
		return changes
	end
	local shown = {}
	for index = 1, math.min(#names, SUMMARY_NAMES) do
		shown[index] = names[index]
	end
	local text = table.concat(shown, ", ")
	if #names > SUMMARY_NAMES then
		text = text .. string.format(" + %d more", #names - SUMMARY_NAMES)
	end
	return text .. "  ·  " .. changes
end

local function AcquireVersionHeader()
	return Acquire("versionHeader", function()
		local header = CreateFrame("Button", nil, content)
		header:SetFrameLevel(content:GetFrameLevel() + 1)
		header.highlight = header:CreateTexture(nil, "HIGHLIGHT")
		header.highlight:SetAllPoints()
		header.highlight:SetColorTexture(1, 1, 1, 0.03)
		header.toggle = header:CreateTexture(nil, "ARTWORK")
		header.toggle:SetSize(14, 14)
		header.toggle:SetPoint("TOPRIGHT", -10, -11)
		header:SetScript("OnClick", function(self)
			openVersions[self.version] = not self.isOpen
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Render()
		end)
		return header
	end)
end

local function AcquireSettingsLink()
	return Acquire("settingsLink", function()
		local link = UI.CreateFlatButton(content, "Settings", 20)
		link:SetFrameLevel(content:GetFrameLevel() + 3)
		link:SetScript("OnClick", function(self)
			ns:OpenSettings(self.search, self.moduleKey)
		end)
		link:SetScript("OnEnter", function(self)
			ShowTooltip(self, self.search, "Show this feature's settings.")
		end)
		link:SetScript("OnLeave", GameTooltip_Hide)
		return link
	end)
end

-- A new feature's on/off switch and Settings link, at the right of its line.
local function AddFeatureControls(module, x, y)
	if module.alwaysOn then -- no switch: just its settings
		local link = AcquireSettingsLink()
		link.search, link.moduleKey = module.name, module.key
		link:SetPoint("TOPLEFT", content, "TOPLEFT", x + 62, y + 1)
		return
	end
	local check = AcquireCheck()
	check:SetSize(22, 22)
	check:SetPoint("TOPLEFT", content, "TOPLEFT", x, y + 3)
	check:SetChecked(IsOn(module.key))
	check:SetEnabled(true)
	check.settingKey = module.key
	check.tooltipTitle, check.tooltipText = module.name, "Turn this feature on or off."
	local label = AcquireText("GameFontHighlightSmall")
	label:SetText(IsOn(module.key) and "On" or "Off")
	label:SetWordWrap(false)
	label:SetTextColor(unpack(IsOn(module.key) and NAME_ON or TEXT_DIM))
	label:SetPoint("LEFT", check, "RIGHT", 2, 1)
	check:SetHitRectInsets(0, -(label:GetStringWidth() + 4), 0, 0) -- "On"/"Off" too, not the Settings button
	local link = AcquireSettingsLink()
	link.search, link.moduleKey = module.name, module.key
	link:SetPoint("TOPLEFT", content, "TOPLEFT", x + 62, y + 1)
end

-- Shades for an entry: the summary near white, points a step down, a tip warm.
local SUMMARY_COLOR = { 0.93, 0.93, 0.93 }
local POINT_COLOR = { 0.74, 0.74, 0.74 }
local TIP_COLOR = { 0.95, 0.82, 0.5 }
local TIP_ICON = "|TInterface\\Common\\help-i:18:18:0:1|t "
local LINE_SPACING = 2 -- between the wrapped lines of a summary, point or tip
local SEEN_BAR = { 1, 1, 1, 0.12 }

-- One changelog entry; returns the y below it. A feature with points (or a tip) is a block:
-- its title with its switch, a summary, bullet points with a hanging indent and a tip, with
-- a bar down its left (orange while it's new to you). Anything else is one line: its title
-- in gold (if it has one), then what changed.
local function AddEntry(entry, x, y, width)
	local markup = ns.whatsNew.Markup
	local module = entry.kind == "new" and entry.module and ns.modules[entry.module]
	local unseen = unseenEntries[entry] == true
	local controls = module and CONTROLS_WIDTH or 0

	if not (entry.points or entry.tip) then
		if unseen then
			local dot = AcquireTexture()
			dot:SetDrawLayer("ARTWORK")
			dot:SetColorTexture(unpack(ACCENT))
			dot:SetSize(6, 6)
			dot:SetPoint("TOPLEFT", content, "TOPLEFT", x + 14, y - 5)
		end
		local text = AcquireText("GameFontHighlight")
		text:SetWidth(width - 40 - controls)
		text:SetText((entry.title and ("|cffffd100" .. entry.title .. "|r   ") or "") .. markup(entry.text))
		text:SetSpacing(LINE_SPACING)
		text:SetTextColor(unpack(unseen and { 1, 1, 1 } or TEXT))
		text:SetPoint("TOPLEFT", content, "TOPLEFT", x + 26, y)
		local height = text:GetStringHeight()
		if module then
			AddFeatureControls(module, x + width - CONTROLS_WIDTH + 4, y)
			height = math.max(height, 20)
		end
		return y - height - 8
	end

	local top = y
	local textX, textWidth = x + 26, width - 40
	local title = AcquireText("GameFontNormalMed3")
	title:SetWordWrap(false)
	title:SetWidth(textWidth - controls)
	title:SetText(entry.title or (module and module.name) or "")
	title:SetTextColor(unpack(NAME_ON))
	title:SetPoint("TOPLEFT", content, "TOPLEFT", textX, y)
	if module and module.stage == "beta" then
		local badge = AcquireBetaBadge()
		badge:SetPoint("LEFT", content, "TOPLEFT", textX + math.min(title:GetStringWidth(), textWidth - controls) + 8, y - 7)
	end
	if module then
		AddFeatureControls(module, x + width - CONTROLS_WIDTH + 4, y + 1)
	end
	y = y - 24

	if entry.text and entry.text ~= "" then
		local summary = AcquireText("GameFontHighlight")
		summary:SetWidth(textWidth)
		summary:SetText(markup(entry.text))
		summary:SetSpacing(LINE_SPACING)
		summary:SetTextColor(unpack(SUMMARY_COLOR))
		summary:SetPoint("TOPLEFT", content, "TOPLEFT", textX, y)
		y = y - summary:GetStringHeight() - 7
	end

	for _, point in ipairs(entry.points or {}) do
		local bullet = AcquireText("GameFontHighlight")
		bullet:SetText("•")
		bullet:SetTextColor(unpack(ACCENT))
		bullet:SetPoint("TOPLEFT", content, "TOPLEFT", textX + 4, y)
		local text = AcquireText("GameFontHighlight")
		text:SetWidth(textWidth - 18)
		text:SetText(markup(point))
		text:SetSpacing(LINE_SPACING)
		text:SetTextColor(unpack(POINT_COLOR))
		text:SetPoint("TOPLEFT", content, "TOPLEFT", textX + 18, y)
		y = y - text:GetStringHeight() - 5
	end

	if entry.tip then
		local tip = AcquireText("GameFontHighlight")
		tip:SetWidth(textWidth)
		tip:SetText(TIP_ICON .. markup(entry.tip))
		tip:SetSpacing(LINE_SPACING)
		tip:SetTextColor(unpack(TIP_COLOR))
		tip:SetPoint("TOPLEFT", content, "TOPLEFT", textX, y - 2)
		y = y - tip:GetStringHeight() - 7
	end

	local bar = AcquireTexture()
	bar:SetDrawLayer("ARTWORK")
	bar:SetColorTexture(unpack(unseen and { ACCENT[1], ACCENT[2], ACCENT[3], 0.9 } or SEEN_BAR))
	bar:SetPoint("TOPLEFT", content, "TOPLEFT", x + 14, top + 1)
	bar:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + 16, y + 4)
	return y - 10
end

local function RenderWhatsNew(x, y, width)
	local title = AcquireText("GameFontNormalLarge")
	title:SetText("What's New")
	title:SetTextColor(1, 1, 1)
	title:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)

	local chat = AcquireCheck()
	chat:SetSize(22, 22)
	chat:SetPoint("TOPLEFT", content, "TOPLEFT", x + width - 210, y + 3)
	chat:SetChecked(ns.whatsNew.ChatEnabled())
	chat:SetEnabled(true)
	chat.settingKey = "whatsNewChat"
	chat.tooltipTitle, chat.tooltipText = "Tell me in chat after an update",
		"One line in chat after NraKit has been updated, saying what's new."
	local chatLabel = AcquireText("GameFontHighlightSmall")
	chatLabel:SetText("Tell me in chat after an update")
	chatLabel:SetWordWrap(false)
	chatLabel:SetTextColor(unpack(TEXT))
	chatLabel:SetPoint("LEFT", chat, "RIGHT", 2, 1)
	chat:SetHitRectInsets(0, -(chatLabel:GetStringWidth() + 4), 0, 0)

	local share = AcquireCheck()
	share:SetSize(22, 22)
	share:SetPoint("TOPLEFT", content, "TOPLEFT", x + width - 210, y - 21)
	share:SetChecked(ns.versionCheck.Enabled())
	share:SetEnabled(true)
	share.settingKey = "versionCheck"
	share.tooltipTitle, share.tooltipText = "Tell me when a newer NraKit is out",
		"NraKit shares its version with other NraKit users in your guild and group (hidden addon messages), and says so in chat when one of them has a newer release. Also needed for /nra who. Off: nothing is sent."
	local shareLabel = AcquireText("GameFontHighlightSmall")
	shareLabel:SetText("Tell me when a newer NraKit is out")
	shareLabel:SetWordWrap(false)
	shareLabel:SetTextColor(unpack(TEXT))
	shareLabel:SetPoint("LEFT", share, "RIGHT", 2, 1)
	share:SetHitRectInsets(0, -(shareLabel:GetStringWidth() + 4), 0, 0)
	y = y - 56

	local newer = ns.versionCheck.Newer()
	if newer then
		local notice = AcquireText("GameFontNormal")
		notice:SetWidth(width - 4)
		notice:SetText(string.format("NraKit %s is out (you have %s). Update through CurseForge or your addon manager.",
			newer, ns.versionCheck.MyVersion()))
		notice:SetTextColor(unpack(ACCENT))
		notice:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
		y = y - notice:GetStringHeight() - 12
	end

	for index, release in ipairs(Releases()) do
		local hasUnseen = false
		for _, entry in ipairs(release.entries) do
			hasUnseen = hasUnseen or unseenEntries[entry] == true
		end
		local open = openVersions[release.version]
		if open == nil then
			open = index <= 2 or hasUnseen
		end
		local top = y

		local header = AcquireVersionHeader()
		header.version, header.isOpen = release.version, open
		header:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		header:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + width, top - 34)
		header.toggle:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")

		local unreleased = release.version == "Unreleased"
		local name = AcquireText("GameFontNormalLarge")
		name:SetText(unreleased and "Next Version" or release.version)
		name:SetWordWrap(false)
		name:SetTextColor(unpack(NAME_ON))
		name:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y - 10)
		local when = AcquireText("GameFontDisableSmall")
		when:SetText(unreleased and "not released yet: you're running a development version" or FormatDate(release.date))
		when:SetWordWrap(false)
		when:SetPoint("LEFT", name, "RIGHT", 8, -1)
		if hasUnseen then
			local badge = AcquireText("GameFontNormalSmall")
			badge:SetText("NEW TO YOU")
			badge:SetWordWrap(false)
			badge:SetTextColor(unpack(ACCENT))
			badge:SetPoint("LEFT", when, "RIGHT", 8, 0)
		end
		y = y - 34

		if not open then
			local summary = AcquireText("GameFontHighlightSmall")
			summary:SetWidth(width - 24)
			summary:SetText(ReleaseSummary(release))
			summary:SetTextColor(unpack(TEXT_DIM))
			summary:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y + 4)
			y = y - summary:GetStringHeight() - 6
		else
			for _, kind in ipairs(KINDS) do
				local shownHeading = false
				for _, entry in ipairs(release.entries) do
					if entry.kind == kind[1] then
						if not shownHeading then
							shownHeading = true
							local heading = AcquireText("GameFontNormalSmall")
							heading:SetText(kind[2]:upper())
							heading:SetTextColor(unpack(ACCENT))
							heading:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y - 2)
							y = y - 20
						end
						y = AddEntry(entry, x, y, width)
					end
				end
			end
		end
		y = y - 6

		local background = AcquireTexture()
		background:SetDrawLayer("BACKGROUND")
		background:SetColorTexture(unpack(PANEL))
		background:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		background:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + width, y)
		y = y - CARD_GAP
	end
	return y
end

------------------------------------------------------------------------------
-- Profiles: which settings this character uses (Profiles.lua)
------------------------------------------------------------------------------

local nameBox -- the Profiles page's name box (one, kept: typing survives a redraw)
local confirming -- { action, name, at }: a click that needs a second one (Delete, Copy, Reset)
local profileError -- why the last New or Rename didn't happen
local CONFIRM_SECONDS = 4

-- A button that does it on a second click (its text asks first).
local function Confirmed(action, name)
	if confirming and confirming.action == action and confirming.name == name and GetTime() - confirming.at <= CONFIRM_SECONDS then
		confirming = nil
		return true
	end
	confirming = { action = action, name = name, at = GetTime() }
	return false
end

local function AsksAgain(action, name)
	return confirming and confirming.action == action and confirming.name == name
		and GetTime() - confirming.at <= CONFIRM_SECONDS
end

local function RenderProfiles(x, y, width)
	local profiles = ns.profiles
	local current = profiles.Current()
	local title = AcquireText("GameFontNormalLarge")
	title:SetText("Profiles")
	title:SetTextColor(1, 1, 1)
	title:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
	local intro = AcquireText("GameFontHighlightSmall")
	intro:SetWidth(width - 4)
	intro:SetText(("This character (%s) uses |cffffd100%s|r. A profile holds every feature's switch, its settings and where things are on screen; your goals, reminders, notes and lists stay as they are, whichever you use.")
		:format(ns:PlayerName() or "?", current))
	intro:SetTextColor(unpack(TEXT))
	intro:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y - 26)
	y = y - 26 - intro:GetStringHeight() - 12

	local function Button(label, action, name, tip, onClick, right)
		local button = AcquireButton()
		local asking = AsksAgain(action, name)
		button:SetText(asking and "Click Again" or label)
		button:SetWidth(button:GetTextWidth() + 24)
		button:SetEnabled(true)
		button.tooltipText = tip
		button.profileAction, button.profileName = action, name
		button:SetPoint("TOPRIGHT", content, "TOPLEFT", right, y - 10)
		button:SetScript("OnClick", function()
			onClick()
			Render()
		end)
		return button
	end

	for _, name in ipairs(profiles.List()) do
		local top = y
		local inUse = name == current
		local label = AcquireText("GameFontNormal")
		label:SetText(name .. (inUse and "  |cff8c8c8c(in use)|r" or ""))
		label:SetTextColor(unpack(inUse and NAME_ON or TEXT))
		label:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y - 10)
		local users = profiles.Characters(name)
		local who = AcquireText("GameFontDisableSmall")
		who:SetWidth(width - 340)
		who:SetText(#users > 0 and ("Used by " .. table.concat(users, ", ")) or "No character uses it yet")
		who:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y - 28)
		local right = x + width - 10
		if inUse then
			local reset = Button("Reset to Defaults", "reset", name,
				"Every feature off and every setting back to NraKit's own (your data stays). Asks again first.", function()
					if Confirmed("reset", name) then
						profiles.Reset()
					end
				end, right)
			right = right - reset:GetWidth() - 6
		else
			if name ~= profiles.DEFAULT then
				local delete = Button("Delete", "delete", name,
					"Its characters go back to Default. Asks again first.", function()
						if Confirmed("delete", name) then
							profiles.Delete(name)
						end
					end, right)
				right = right - delete:GetWidth() - 6
			end
			local copy = Button("Copy Into Mine", "copy", name,
				("Its settings into %s (the one in use). Asks again first."):format(current), function()
					if Confirmed("copy", name) then
						profiles.CopyFrom(name)
					end
				end, right)
			right = right - copy:GetWidth() - 6
			Button("Use", "use", name, "Switch this character to it: its settings at once.", function()
				confirming = nil
				profiles.Switch(name)
			end, right)
		end
		y = y - 28 - who:GetStringHeight() - 10
		local background = AcquireTexture()
		background:SetDrawLayer("BACKGROUND")
		background:SetColorTexture(unpack(PANEL))
		background:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		background:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + width, y)
		y = y - 4
	end

	-- A new one (a copy of the one in use), or a new name for the one in use.
	y = y - 10
	local heading = AcquireText("GameFontNormal")
	heading:SetText("New Profile or New Name")
	heading:SetTextColor(1, 1, 1)
	heading:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
	y = y - 24
	if not nameBox then
		nameBox = UI.CreateTextBox(content, 220, "Name")
		nameBox:SetFrameLevel(content:GetFrameLevel() + 3)
		nameBox:SetScript("OnEnterPressed", function(self)
			local made, why = ns.profiles.New(self:GetText())
			profileError = not made and why or nil
			if made then
				self:SetText("")
				self:ClearFocus()
			end
			Render()
		end)
	end
	nameBox:ClearAllPoints()
	nameBox:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
	nameBox:Show()
	local function Named(fn)
		local made, why = fn(nameBox:GetText())
		profileError = not made and why or nil
		if made then
			nameBox:SetText("")
			nameBox:ClearFocus()
		end
	end
	local new = AcquireButton()
	new:SetText("New (a Copy of This One)")
	new:SetWidth(new:GetTextWidth() + 24)
	new:SetEnabled(true)
	new.tooltipText = "A new profile with the settings in use, and this character on it."
	new.profileAction = "new"
	new:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
	new:SetScript("OnClick", function()
		Named(profiles.New)
		Render()
	end)
	local rename = AcquireButton()
	rename:SetText("Rename This One")
	rename:SetWidth(rename:GetTextWidth() + 24)
	rename:SetEnabled(current ~= profiles.DEFAULT)
	rename.tooltipText = current ~= profiles.DEFAULT and ("A new name for %s."):format(current) or "Default keeps its name."
	rename.profileAction = "rename"
	rename:SetPoint("LEFT", new, "RIGHT", 6, 0)
	rename:SetScript("OnClick", function()
		Named(profiles.Rename)
		Render()
	end)
	y = y - 30
	if profileError then
		local why = AcquireText("GameFontHighlightSmall")
		why:SetText(profileError)
		why:SetTextColor(1, 0.4, 0.3)
		why:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
		y = y - 18
	end
	local tip = AcquireText("GameFontDisableSmall")
	tip:SetWidth(width - 4)
	tip:SetText("Switch from a macro too: /nra profile <name>.")
	tip:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y - 4)
	return y - 24
end

------------------------------------------------------------------------------
-- Starter packs: a set of features for how you play, on with one click
------------------------------------------------------------------------------

local STARTER_PACKS = {
	{ name = "Questing", keys = { "questTracker", "questLevel", "questRewardValue", "turnInQuests", "unspentTalents",
		"unlearnedAbilities", "wowheadLink" } },
	{ name = "Gathering & Farming", keys = { "farmGoals", "inventoryTracker", "bagTithe", "openClams",
		"doubleClickFishing", "campfireTimer" } },
	{ name = "Auction House & Mail", keys = { "sellList", "auctionatorPrices", "mail", "wishlist", "itemLookup" } },
	{ name = "Everyday Comforts", keys = { "microMenuNotifications", "classColorHealthBars", "reminders", "inspectAnything",
		"leaveGroup", "nraButton" } },
}
ns.starterPacks = STARTER_PACKS

-- Turns on a pack's features that are off; says which in chat.
local function TurnOnPack(pack)
	local turned = {}
	for _, key in ipairs(pack.keys) do
		if ns.modules[key] and not IsOn(key) then
			ns:SetSetting(key, true)
			table.insert(turned, ns.modules[key].name)
		end
	end
	if #turned > 0 then
		ns:Print(("%s: turned on %s."):format(pack.name, table.concat(turned, ", ")))
	end
	Render()
end

-- At the top of All Features, until hidden: each pack, its features, and Turn On.
local function RenderStarterPacks(x, y, width)
	local title = AcquireText("GameFontNormalLarge")
	title:SetText("Starter Packs")
	title:SetTextColor(1, 1, 1)
	title:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
	local hide = AcquireButton()
	hide:SetText("Hide")
	hide:SetWidth(hide:GetTextWidth() + 24)
	hide.tooltipText = "Hide the starter packs (every feature is still here, each with its own switch)."
	hide:SetPoint("TOPRIGHT", content, "TOPLEFT", x + width, y + 2)
	hide:SetScript("OnClick", function()
		NraKitDB.starterPacksHidden = true
		Render()
	end)
	local intro = AcquireText("GameFontHighlightSmall")
	intro:SetWidth(width - 4)
	intro:SetText("Every feature starts off. Turn on a few that go together for how you play; each keeps its own switch below, to turn off what you don't want.")
	intro:SetTextColor(unpack(TEXT))
	intro:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y - 26)
	y = y - 26 - intro:GetStringHeight() - 10
	for _, pack in ipairs(STARTER_PACKS) do
		local top, names, off = y, {}, 0
		for _, key in ipairs(pack.keys) do
			local module = ns.modules[key]
			if module then
				table.insert(names, IsOn(key) and module.name or ("|cff8c8c8c" .. module.name .. "|r"))
				off = off + (IsOn(key) and 0 or 1)
			end
		end
		local name = AcquireText("GameFontNormal")
		name:SetText(pack.name)
		name:SetTextColor(unpack(NAME_ON))
		name:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y - 10)
		local list = AcquireText("GameFontHighlightSmall")
		list:SetWidth(width - 150)
		list:SetText(table.concat(names, ", "))
		list:SetTextColor(unpack(TEXT))
		list:SetPoint("TOPLEFT", content, "TOPLEFT", x + 12, y - 28)
		local button = AcquireButton()
		button:SetText(off > 0 and "Turn On" or "All On")
		button:SetWidth(110)
		button:SetEnabled(off > 0)
		button.tooltipText = off > 0 and "Turns on the ones that are off (in grey)." or "They're all on."
		button:SetPoint("TOPRIGHT", content, "TOPLEFT", x + width - 10, y - 10)
		button.pack = pack
		button:SetScript("OnClick", function(self)
			TurnOnPack(self.pack)
		end)
		y = y - 28 - list:GetStringHeight() - 10
		local background = AcquireTexture()
		background:SetDrawLayer("BACKGROUND")
		background:SetColorTexture(unpack(PANEL))
		background:SetPoint("TOPLEFT", content, "TOPLEFT", x, top)
		background:SetPoint("BOTTOMRIGHT", content, "TOPLEFT", x + width, y)
		y = y - 4
	end
	return y - 16
end

local function SetScroll(value)
	scrollFrame:SetScroll(value)
end

local function UpdateNav()
	local searching = query ~= ""
	for _, button in ipairs(navButtons) do
		local on, total = 0, 0
		for _, module in ipairs(button.modules) do
			total = total + 1
			if IsOn(module.key) then
				on = on + 1
			end
		end
		button.count:SetText(on .. "/" .. total)
		button:SetSelected(not searching and not showWhatsNew and not showProfiles and button.section == selectedSection
			and button.subsection == selectedSubsection)
	end
	local unseen = ns.whatsNew.UnseenCount()
	whatsNewButton:SetSelected(not searching and showWhatsNew)
	profilesButton:SetSelected(not searching and showProfiles)
	profilesButton.text:SetText("Profile: " .. ns.profiles.Current())
	whatsNewButton.dot:SetShown(unseen > 0)
	whatsNewButton.count:SetText(unseen > 0 and tostring(unseen) or "")
end

function Render()
	if not frame then
		return
	end
	local scroll = scrollFrame:GetVerticalScroll()
	pool:ReleaseAll()
	-- Modules' own frames show again only where they're drawn this time.
	for custom in pairs(customShown) do
		custom:Hide()
	end
	wipe(customShown)

	local width = content:GetWidth() - 2 * PAD
	local x, y = PAD, -PAD
	local shown = 0
	local enabledOnly = enabledOnlyCheck:GetChecked()

	if nameBox then
		nameBox:Hide()
	end
	if showProfiles and query == "" then
		y = RenderProfiles(x, y, width)
		content:SetHeight(-y + PAD)
		UpdateNav()
		SetScroll(scroll)
		return
	end
	if showWhatsNew and query == "" then
		EnterWhatsNew()
		y = RenderWhatsNew(x, y, width)
		content:SetHeight(-y + PAD)
		UpdateNav()
		SetScroll(scroll)
		return
	end

	if query == "" and not selectedSection and not enabledOnly and not NraKitDB.starterPacksHidden then
		y = RenderStarterPacks(x, y, width)
	end

	for _, section in ipairs(ns:GetSections()) do
		if query ~= "" or not selectedSection or selectedSection == section.name then
			-- A subsection (e.g. Warrior): just its features, their options open.
			local subsection = query == "" and selectedSubsection
			local cards = {}
			for _, module in ipairs(section.modules) do
				local match = MatchModule(module, section.name)
				if match and (not enabledOnly or IsOn(module.key))
					and (not subsection or module.subsection == subsection) then
					table.insert(cards, { module = module, forceOpen = match == "options" or subsection ~= nil })
				end
			end
			-- The section of an always-on feature (Alerts & Toasts) picked: its options are all
			-- there is to see, so they're open (under All Features it folds like the rest).
			if #cards == 1 and selectedSection and query == "" and cards[1].module.alwaysOn then
				cards[1].forceOpen = true
			end
			if #cards > 0 then
				if shown > 0 then
					y = y - 10
				end
				local heading = AcquireText("GameFontNormalLarge")
				heading:SetText(subsection and (section.name .. "  >  " .. subsection) or section.name)
				heading:SetTextColor(1, 1, 1)
				heading:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y)
				y = y - 28
				for _, card in ipairs(cards) do
					if card.module.key == focusKey then
						scroll, focusKey = -y - PAD, nil
					end
					y = AddCard(card.module, x, y, width, card.forceOpen)
					shown = shown + 1
				end
			end
		end
	end

	if shown == 0 then
		local empty = AcquireText("GameFontDisable")
		empty:SetText(query ~= "" and string.format("No features match \"%s\".", query) or "No features to show.")
		empty:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, y - 4)
		y = y - 30
	end

	focusKey = nil
	content:SetHeight(-y + PAD)
	UpdateNav()
	SetScroll(scroll)
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------

local function CreateNavButton(parent, label, section, modules, subsection)
	local indent = subsection and SUBSECTION_INDENT or 0
	local button = UI.CreateNavButton(parent, SIDEBAR_WIDTH - 2 * PAD - indent, subsection and 22 or 26, label)
	button.section, button.modules, button.subsection = section, modules, subsection
	button.indent = indent
	if subsection then
		button.text:SetFontObject("GameFontHighlightSmall")
	end

	button:SetScript("OnClick", function(self)
		selectedSection, selectedSubsection = self.section, self.subsection
		showWhatsNew, showProfiles = false, false
		if query ~= "" then
			searchBox:SetText("") -- also re-renders
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		SetScroll(0)
		Render()
	end)
	table.insert(navButtons, button)
	return button
end

local function MarkNewModules()
	wipe(newModules)
	local firstOpen = NraKitDB.seenModules == nil
	NraKitDB.seenModules = NraKitDB.seenModules or {}
	for _, module in ipairs(ns.moduleOrder) do
		if not firstOpen and not NraKitDB.seenModules[module.key] then
			newModules[module.key] = true
		end
		NraKitDB.seenModules[module.key] = true
	end
end

local function CreateWindow()
	frame = UI.CreateWindow("NraKitOptionsFrame", "NraKit", WIDTH, HEIGHT, SIDEBAR_WIDTH, "settings")
	local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
	if version and not version:find("@", 1, true) then
		local versionText = frame.titleBar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		versionText:SetPoint("RIGHT", frame.titleBar, "RIGHT", -36, 0)
		versionText:SetText(version)
	end
	local sidebar = frame.sidebar

	searchBox = UI.CreateSearchBox(sidebar, SIDEBAR_WIDTH - 2 * PAD - 6, function(text)
		query = text
		SetScroll(0)
		Render()
	end)
	searchBox:SetPoint("TOPLEFT", PAD + 6, -PAD)

	whatsNewButton = UI.CreateNavButton(sidebar, SIDEBAR_WIDTH - 2 * PAD, 26, "What's New")
	whatsNewButton:SetPoint("TOPLEFT", PAD, -PAD - 34)
	whatsNewButton.dot = whatsNewButton:CreateTexture(nil, "OVERLAY")
	whatsNewButton.dot:SetColorTexture(unpack(ACCENT))
	whatsNewButton.dot:SetSize(6, 6)
	whatsNewButton.dot:SetPoint("RIGHT", whatsNewButton.count, "LEFT", -5, 0)
	whatsNewButton:SetScript("OnClick", function()
		ns:OpenWhatsNew()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end)

	-- Profiles: the one in use, and its page.
	profilesButton = UI.CreateNavButton(sidebar, SIDEBAR_WIDTH - 2 * PAD, 26, "Profiles")
	profilesButton:SetPoint("TOPLEFT", whatsNewButton, "BOTTOMLEFT", 0, -2)
	profilesButton:SetScript("OnClick", function()
		ns:OpenProfiles()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end)

	local anchor = CreateNavButton(sidebar, "All Features", nil, ns.moduleOrder)
	anchor:SetPoint("TOPLEFT", profilesButton, "BOTTOMLEFT", 0, -10)
	for _, section in ipairs(ns:GetSections()) do
		local button = CreateNavButton(sidebar, section.name, section.name, section.modules)
		button:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -anchor.indent, -2)
		anchor = button
		for _, subsection in ipairs(section.subsections) do
			local subButton = CreateNavButton(sidebar, subsection.name, section.name, subsection.modules, subsection.name)
			subButton:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", SUBSECTION_INDENT - anchor.indent, -2)
			anchor = subButton
		end
	end

	enabledOnlyCheck = CreateFrame("CheckButton", nil, sidebar, "UICheckButtonTemplate")
	enabledOnlyCheck:SetSize(22, 22)
	enabledOnlyCheck:SetPoint("BOTTOMLEFT", PAD, 44)
	enabledOnlyCheck.Text:SetFontObject("GameFontHighlightSmall")
	enabledOnlyCheck.Text:SetText("Enabled Only")
	enabledOnlyCheck:SetHitRectInsets(0, -80, 0, 0)
	enabledOnlyCheck:SetScript("OnClick", function()
		SetScroll(0)
		Render()
	end)

	local blizzard = CreateFrame("Button", nil, sidebar, "UIPanelButtonTemplate")
	blizzard:SetSize(SIDEBAR_WIDTH - 2 * PAD, 22)
	blizzard:SetPoint("BOTTOMLEFT", PAD, PAD)
	blizzard:SetText("Blizzard Settings")
	blizzard:SetScript("OnClick", function()
		frame:Hide()
		ns:OpenBlizzardSettings()
	end)

	-- Feature list
	scrollFrame = UI.CreateScrollArea(frame.body)
	scrollFrame:SetPoint("TOPLEFT")
	scrollFrame:SetPoint("BOTTOMRIGHT", -13, 0)
	content = scrollFrame.content
	content:SetWidth(WIDTH - SIDEBAR_WIDTH - 15)

	frame:HookScript("OnShow", function()
		MarkNewModules()
		Render()
	end)
	frame:HookScript("OnHide", function()
		wipe(newModules)
		wipe(unseenEntries)
	end)
end

-- /nra (and the button on the Blizzard page) toggles the window.
-- With a search (e.g. "farm goals"), always shows the window filtered to it, with
-- expandKey's options open; without, toggles.
function ns:OpenSettings(search, expandKey)
	if not frame then
		CreateWindow()
	end
	if search then
		if expandKey then
			expanded[expandKey] = true
			focusKey = expandKey -- (the search can match others before it)
		end
		showWhatsNew, showProfiles = false, false
		frame:Show()
		searchBox:SetText(search)
		Render()
	else
		frame:SetShown(not frame:IsShown())
	end
end

-- Another profile in use (or one made, renamed, deleted): the window shows it.
ns.profiles.OnChanged(function()
	if frame and frame:IsShown() then
		Render()
	end
end)

-- The window on its Profiles page.
function ns:OpenProfiles()
	if not frame then
		CreateWindow()
	end
	showWhatsNew, showProfiles = false, true
	if query ~= "" then
		searchBox:SetText("") -- also re-renders
	end
	SetScroll(0)
	if frame:IsShown() then
		Render()
	else
		frame:Show()
	end
end

-- /nra new: the window on What's New (always shown, never toggled closed).
function ns:OpenWhatsNew()
	if not frame then
		CreateWindow()
	end
	showWhatsNew, showProfiles = true, false
	if query ~= "" then
		searchBox:SetText("") -- also re-renders
	end
	SetScroll(0)
	if frame:IsShown() then
		Render()
	else
		frame:Show()
	end
end

UI.RegisterTab({
	key = "settings", label = "Settings", menuLabel = "Settings", order = 1, frameName = "NraKitOptionsFrame",
	open = function()
		ns:OpenSettings()
	end,
})
