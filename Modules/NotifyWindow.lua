local _, ns = ...

-- The Notify window (/nra notify), a tab of NraKit's window. While the feature is off, opening
-- it shows the shared "feature is off" page instead (UI.ShowTab), with a button to turn it on.
-- Active: what you're waiting for; click one (or Edit) to change it. Done: notifications that
-- fired once, with when and what fired them; Re-arm puts one back. New Notification (or Edit)
-- swaps the list for a form: the trigger (Chat, Value, Buff or Debuff, Event) and its own
-- fields, only-when conditions, how it fires, zone, characters, a note and a sound. A trigger's
-- fields are { key, kind, label, hint?, showIf(rule)? } with kind "text" (target = a Use
-- Target button), "chips" (several of choices { key, label, tip }), "radio" (one of choices
-- { value, label, tip? }), "examples" (choices { label, text, channels } fill in the form) or
-- "lines" (a Value's lines).

local UI = ns.UI
local notify = ns.notify
local WIDTH, HEIGHT = UI.WINDOW_WIDTH, UI.WINDOW_HEIGHT
local PAD = UI.PAD
local ROW_HEIGHT = 58
local TOP_HEIGHT = 44
local FOOTER_HEIGHT = 30
local LABEL_WIDTH = 110
local COOLDOWNS = { 10, 30, 60, 300, 900, 3600 } -- seconds an every-time notification waits to fire again

local HELP = "Get an alert when something happens. For example:\n"
	.. "  - an NPC starts their patrol: target them and type |cffffd100/nra notify from|r\n"
	.. "  - someone in Trade says \"LF tank\": |cffffd100/nra notify text LF tank|r\n"
	.. "  - your bags are nearly full, Well Fed is gone, you've landed, something attacks you while\n"
	.. "    you're AFK: click New Notification and pick Value, Buff or Debuff, or Event.\n\n"
	.. "A notification fires once (then waits in Done, to re-arm) or every time."

local frame, scroll, listPanel, form, footerLeft, clearDone, newButton
local tabChips = {}
local pool = UI.CreatePool()
local formPool = UI.CreatePool()
local view = "active" -- or "done"
local draft, editingID -- the form's rule, and the rule it edits (nil: a new one)
local Render, RenderForm

local function MakeLabel(parent, text, font)
	local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	label:SetText(text)
	label:SetJustifyH("LEFT")
	return label
end

local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, each in pairs(value) do
		copy[key] = Copy(each)
	end
	return copy
end

local function When(timestamp)
	if not timestamp then
		return ""
	end
	if date("%Y%m%d", timestamp) == date("%Y%m%d") then
		return date("%H:%M", timestamp)
	end
	return date("%d %b %H:%M", timestamp)
end

local function Counts()
	local active, done = 0, 0
	for _, rule in ipairs(notify.Rules()) do
		if rule.done then
			done = done + 1
		else
			active = active + 1
		end
	end
	return active, done
end

------------------------------------------------------------------------------
-- The form
------------------------------------------------------------------------------

local function OpenForm(rule)
	editingID = rule and rule.id
	draft = rule and Copy(rule) or notify.New(notify.Types()[1].key)
	form.error:SetText("")
	Render()
	form.scroll:SetScroll(0)
end

local function CloseForm()
	draft, editingID = nil, nil
	if notify.StopAuraSuggestions then
		notify.StopAuraSuggestions() -- a spell search going on
	end
	notify.ReleaseSuggestions()
	Render()
end

-- The text boxes into the draft (empty: not set). A box can belong to a table in the draft
-- (a Value line) and hold a number.
local function ReadBoxes()
	for _, box in ipairs(form.boxes) do
		local text = strtrim(box:GetText() or "")
		local value = text ~= "" and text or nil
		if box.numeric then
			value = tonumber(value)
		end
		box.target[box.fieldKey] = value
	end
end

local function Save()
	ReadBoxes()
	draft.zoneTyping = nil
	local problem = notify.Validate(draft)
	if problem then
		form.error:SetText(problem)
		return
	end
	if editingID then
		notify.Replace(editingID, draft)
	else
		notify.Add(draft)
	end
	view = "active"
	CloseForm()
end

-- The form's widgets all live in its scroll area's content (form.content); a row starts right
-- of its label, and chip rows wrap at the right edge.
local ROW = 30 -- a row's height
local WRAP = 26 -- a wrapped chip row's
local function RowRight()
	return WIDTH - 15 - PAD
end

-- suggest(query, list) -> items, footer: suggestions under the box as you type (see
-- UI.AttachAutocomplete); nil for none.
local function TextBox(fieldKey, width, target, numeric, hint, suggest)
	local box = formPool:Acquire("box", function()
		local editBox = UI.CreateTextBox(form.content, 200)
		editBox.autocomplete = UI.AttachAutocomplete(editBox, function(query)
			if editBox.suggest then
				return editBox.suggest(query, editBox.autocomplete)
			end
		end)
		return editBox
	end)
	box.fieldKey, box.target, box.numeric, box.suggest = fieldKey, target or draft, numeric, suggest
	box.autocomplete:SetWidth(math.max(width, 260))
	box:SetWidth(width)
	box:SetHint(hint)
	local value = box.target[fieldKey]
	box:SetText(value ~= nil and tostring(value) or "")
	table.insert(form.boxes, box)
	return box
end

local REMOVE_ICON = "Interface\\Buttons\\UI-StopButton"

-- A chip. kind: nil (pick one), "check" (pick several: a checkmark while on) or "remove" (a
-- chosen condition: an x, click to remove it).
local function Chip(label, selected, onClick, tip, kind)
	local chip = formPool:Acquire("chip", function()
		local button = UI.CreateFlatButton(form.content, "", 22)
		button:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			ReadBoxes() -- keep what's typed: the form is drawn again
			self.onClick()
			RenderForm()
		end)
		button:SetScript("OnEnter", function(self)
			if self.tip then
				UI.ShowTooltip(self, self.text:GetText(), self.tip)
			end
		end)
		button:SetScript("OnLeave", GameTooltip_Hide)
		button.remove = button:CreateTexture(nil, "OVERLAY")
		button.remove:SetSize(10, 10)
		button.remove:SetPoint("RIGHT", -7, 0)
		button.remove:SetTexture(REMOVE_ICON)
		return button
	end)
	chip.text:SetText(label)
	chip.text:ClearAllPoints()
	chip.text:SetPoint("CENTER")
	if chip.check then
		chip.check:Hide()
	end
	chip.remove:SetShown(kind == "remove")
	if kind == "check" then
		UI.SetChipChecked(chip, selected)
	elseif kind == "remove" then
		chip:SetSelected(true)
		chip.text:ClearAllPoints()
		chip.text:SetPoint("LEFT", 10, 0)
		chip:SetWidth(chip.text:GetStringWidth() + 34)
	else
		chip:SetSelected(selected)
		chip:SetWidth(chip.text:GetStringWidth() + 22)
	end
	chip.onClick, chip.tip = onClick, tip
	return chip
end

-- A field's label: quiet, left of its row.
local function FieldLabel(text, y)
	local label = formPool:Acquire("label", function()
		local fontString = MakeLabel(form.content, "", "GameFontHighlight")
		fontString:SetTextColor(unpack(UI.TEXT_DIM))
		return fontString
	end)
	label:SetText(text)
	label:SetPoint("TOPLEFT", form.content, "TOPLEFT", PAD + 18, y - 5)
	return label
end

-- A section: its name in small gold capitals and a hairline to the right edge.
local function Section(text, y)
	local header = formPool:Acquire("section", function()
		local frame = CreateFrame("Frame", nil, form.content)
		frame:SetHeight(16)
		frame.text = MakeLabel(frame, "", "GameFontNormalSmall")
		frame.text:SetPoint("LEFT")
		frame.text:SetTextColor(unpack(UI.GOLD))
		frame.line = frame:CreateTexture(nil, "ARTWORK")
		frame.line:SetColorTexture(unpack(UI.EDGE))
		frame.line:SetHeight(1)
		frame.line:SetPoint("LEFT", frame.text, "RIGHT", 10, 0)
		frame.line:SetPoint("RIGHT")
		return frame
	end)
	header.text:SetText(text:upper())
	header:SetPoint("TOPLEFT", form.content, "TOPLEFT", PAD + 4, y)
	header:SetPoint("RIGHT", form.content, "RIGHT", -PAD, 0)
	return y - 26
end

local function Hint(text, anchor)
	local hint = formPool:Acquire("hint", function()
		return MakeLabel(form.content, "", "GameFontDisableSmall")
	end)
	hint:SetText(text)
	hint:SetPoint("LEFT", anchor, "RIGHT", 10, 0)
	return hint
end

-- Puts a widget at the start of a row (right of its label).
local function AtRow(widget, y, x)
	widget:SetPoint("TOPLEFT", form.content, "TOPLEFT", PAD + LABEL_WIDTH + (x or 0), y)
	return widget
end

-- A row of chips at y, wrapping at the right edge; each { label, selected, onClick, tip }.
-- Returns the last chip and how much lower than y the row ends (0 for one line).
local function ChipRow(chips, y, kind, startX)
	local left = PAD + LABEL_WIDTH
	local x, line, last = left + (startX or 0), 0, nil
	for _, each in ipairs(chips) do
		local chip = Chip(each[1], each[2], each[3], each[4], kind)
		local width = chip:GetWidth()
		if x + width > RowRight() and x > left then
			x, line = left, line + 1
		end
		chip:SetPoint("TOPLEFT", form.content, "TOPLEFT", x, y - line * WRAP)
		x = x + width + 4
		last = chip
	end
	return last, line * WRAP, x
end

local function SmallButton(label, onClick)
	local button = formPool:Acquire("button", function()
		local flat = UI.CreateFlatButton(form.content, "", 22)
		flat:SetScript("OnClick", function(self)
			self.onClick(self)
		end)
		return flat
	end)
	button.text:SetText(label)
	button:SetWidth(button.text:GetStringWidth() + 22)
	button.onClick = onClick
	return button
end

-- A text link (the "Try:" examples): no box, brightens under the mouse.
local function Link(label, onClick, tip)
	local link = formPool:Acquire("link", function()
		local button = CreateFrame("Button", nil, form.content)
		button:SetHeight(18)
		button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		button.text:SetPoint("LEFT")
		button:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			ReadBoxes()
			self.onClick()
			RenderForm()
		end)
		button:SetScript("OnEnter", function(self)
			self.text:SetTextColor(unpack(UI.GOLD))
			if self.tip then
				UI.ShowTooltip(self, self.text:GetText(), self.tip)
			end
		end)
		button:SetScript("OnLeave", function(self)
			self.text:SetTextColor(unpack(UI.ACCENT))
			GameTooltip_Hide()
		end)
		return button
	end)
	link.text:SetText(label)
	link.text:SetTextColor(unpack(UI.ACCENT))
	link:SetWidth(link.text:GetStringWidth() + 2)
	link.onClick, link.tip = onClick, tip
	return link
end

-- A dropdown: get() -> value, set(value), choices = { { value, label }, ... } or a function.
local function ChoiceSelect(width, get, set, choices)
	local select = formPool:Acquire("choice", function()
		local holder = { get = function() end, choices = {} }
		holder.button = UI.CreateChoiceSelect(form.content, {
			get = function()
				return holder.get()
			end,
			set = function(value)
				ReadBoxes()
				holder.set(value)
				RenderForm()
			end,
			choices = function()
				return type(holder.choices) == "function" and holder.choices() or holder.choices
			end,
		})
		holder.button.holder = holder
		return holder.button
	end)
	local holder = select.holder
	holder.get, holder.set, holder.choices = get, set, choices
	select:SetWidth(width)
	select:Refresh()
	return select
end

local HOLDS = { 3, 10, 30, 60 } -- seconds something must stay true (For at Least)
local ALL_NONE_FROM = 5 -- a pick-several row with more chips than this gets All and None
local SHOW_FOR_MIN, SHOW_FOR_MAX = 3, 30 -- seconds a card can show (Shown For)

-- A Value trigger's lines: each a value, at least or at most, an amount (and what it's about).
local function RenderLines(field, triggerType, y)
	draft.lines = draft.lines or {}
	local values, byKey = {}, {}
	for _, value in ipairs(triggerType.values) do
		table.insert(values, { value.key, value.label })
		byKey[value.key] = value
	end
	for index, line in ipairs(draft.lines) do
		local value = byKey[line.value] or triggerType.values[1]
		FieldLabel(index == 1 and field.label or "and", y)
		local select = AtRow(ChoiceSelect(170, function()
			return line.value
		end, function(key)
			if line.value ~= key then
				line.value, line.param, line.paramID = key, nil, nil
				line.amount = byKey[key].defaultAmount or line.amount
			end
		end, values), y)
		ChipRow({
			{ "At Least", line.op ~= "atMost", function() line.op = "atLeast" end },
			{ "At Most", line.op == "atMost", function() line.op = "atMost" end },
		}, y, nil, 178)
		local amount
		if value.choices then
			amount = ChoiceSelect(110, function()
				return line.amount
			end, function(choice)
				line.amount = choice
			end, value.choices)
		else
			amount = TextBox("amount", 64, line, true, "Amount")
		end
		amount:SetPoint("LEFT", select, "RIGHT", 150, 0)
		if value.param then
			TextBox("param", 150, line, false, value.param.hint, value.param.Suggest):SetPoint("LEFT", amount, "RIGHT", 8, 0)
		end
		if #draft.lines > 1 then
			local remove = SmallButton("Remove", function()
				ReadBoxes()
				table.remove(draft.lines, index)
				RenderForm()
			end)
			remove:SetPoint("TOPRIGHT", form.content, "TOPRIGHT", -PAD, y)
		end
		y = y - ROW
	end
	if #draft.lines < (field.max or 3) then
		local addLine = AtRow(SmallButton("Add Line", function()
			ReadBoxes()
			table.insert(draft.lines, triggerType.NewLine())
			RenderForm()
		end), y)
		Hint("All the lines must be true at once", addLine)
		y = y - ROW
	end
	return y
end

-- One of the trigger's own fields at y; returns the next y.
local function RenderField(field, triggerType, y)
	if field.showIf and not field.showIf(draft) then
		return y
	end
	if field.label then
		FieldLabel(field.label, y)
	end
	if field.kind == "text" then
		local box = AtRow(TextBox(field.key, 260, nil, false, field.hint, field.suggest), y)
		if field.target then
			SmallButton("Use Target", function()
				local name = UnitExists("target") and UnitName("target")
				if name and not (issecretvalue and issecretvalue(name)) then
					local _, surname = UnitName("target")
					if surname and not (issecretvalue and issecretvalue(surname)) and surname ~= "" then
						name = name .. " " .. surname
					end
					box:SetText(name)
				end
			end):SetPoint("LEFT", box, "RIGHT", 8, 0)
		end
	elseif field.kind == "chips" then
		-- Several of them: each on or off, with a checkmark.
		draft[field.key] = draft[field.key] or {}
		local picked = draft[field.key]
		local long = #field.choices > ALL_NONE_FROM
		local chips = {}
		for _, choice in ipairs(field.choices) do
			table.insert(chips, { choice.label, picked[choice.key] == true, function()
				if long and IsShiftKeyDown() then
					-- Shift-click: only this one.
					wipe(picked)
					picked[choice.key] = true
				else
					picked[choice.key] = not picked[choice.key] or nil
				end
			end, (choice.tip and (choice.tip .. "\n\n") or "") .. (long and "|cff999999Shift-click: only this one.|r" or "") })
		end
		local _, extra, x = ChipRow(chips, y, "check")
		-- A long row: All and None at its end (on a line of their own if they don't fit).
		if long then
			local all = Link("All", function()
				for _, choice in ipairs(field.choices) do
					picked[choice.key] = true
				end
			end, "Tick them all.")
			local none = Link("None", function()
				wipe(picked)
			end, "Untick them all, then pick the ones you want.")
			local dot = formPool:Acquire("hint", function()
				return MakeLabel(form.content, "", "GameFontDisableSmall")
			end)
			dot:SetText("·")
			if x + all:GetWidth() + none:GetWidth() + 30 > RowRight() then
				extra = extra + WRAP
				x = PAD + LABEL_WIDTH
			end
			all:SetPoint("TOPLEFT", form.content, "TOPLEFT", x + 10, y - extra - 3)
			dot:SetPoint("LEFT", all, "RIGHT", 5, 0)
			none:SetPoint("LEFT", dot, "RIGHT", 5, 0)
		end
		y = y - extra
	elseif field.kind == "radio" then
		-- One of them: { value, label, tip? }.
		local chips = {}
		for _, choice in ipairs(field.choices) do
			table.insert(chips, { choice[2], draft[field.key] == choice[1], function()
				draft[field.key] = choice[1]
			end, choice[3] })
		end
		local _, extra = ChipRow(chips, y)
		y = y - extra
	elseif field.kind == "examples" then
		-- Ready-made, as small links under the box above: picking one fills in the form.
		local try = formPool:Acquire("hint", function()
			return MakeLabel(form.content, "", "GameFontDisableSmall")
		end)
		try:SetText("Try:")
		AtRow(try, y + 6, 2)
		local anchor = try
		for _, example in ipairs(field.choices) do
			local link = Link(example.label, function()
				draft.from, draft.text, draft.channels = nil, example.text, Copy(example.channels)
			end, "Fills in: \"" .. example.text .. "\" in System messages.")
			link:SetPoint("LEFT", anchor, "RIGHT", anchor == try and 6 or 14, 0)
			anchor = link
		end
		return y - 20
	elseif field.kind == "lines" then
		return RenderLines(field, triggerType, y)
	end
	return y - ROW
end

-- Only When: every "when it counts" setting as a removable chip, and Add Condition for more.
local function RenderOnlyWhen(triggerType, y)
	draft.conditions = draft.conditions or {}
	local chips = {}
	for _, condition in ipairs(notify.CONDITIONS) do
		local wanted = draft.conditions[condition.key]
		if wanted ~= nil then
			table.insert(chips, { wanted and condition.yes or condition.no, true, function()
				draft.conditions[condition.key] = nil
			end, "Click to remove." })
		end
	end
	if draft.zone and not draft.zoneTyping then
		table.insert(chips, { "In " .. draft.zone, true, function()
			draft.zone = nil
		end, "Click to remove." })
	end
	if draft.character then
		table.insert(chips, { "Only " .. draft.character, true, function()
			draft.character = nil
		end, "Click to remove." })
	end
	if triggerType.state and (draft.hold or 0) > 0 then
		table.insert(chips, { "For at least " .. notify.FormatCooldown(draft.hold), true, function()
			draft.hold = nil
		end, "Only once it has stayed true this long. Click to remove." })
	end
	local _, extra, x = ChipRow(chips, y, "remove")
	local me = ns:PlayerName() or "this character"
	local add = SmallButton("Add Condition", function(self)
		ReadBoxes()
		MenuUtil.CreateContextMenu(self, function(_, root)
			root:CreateTitle("Only when...")
			for _, condition in ipairs(notify.CONDITIONS) do
				if draft.conditions[condition.key] == nil then
					for _, value in ipairs({ true, false }) do
						root:CreateButton(value and condition.yes or condition.no, function()
							draft.conditions[condition.key] = value
							RenderForm()
						end)
					end
				end
			end
			root:CreateDivider()
			for _, zone in ipairs({ GetSubZoneText(), GetRealZoneText() }) do
				if type(zone) == "string" and zone ~= "" then
					root:CreateButton("In " .. zone, function()
						draft.zone, draft.zoneTyping = zone, nil
						RenderForm()
					end)
				end
			end
			root:CreateButton("In Another Zone...", function()
				draft.zoneTyping = true
				RenderForm()
			end)
			root:CreateButton("Only on " .. me, function()
				draft.character = me
				RenderForm()
			end)
			if triggerType.state then
				local hold = root:CreateButton("For at Least...")
				for _, seconds in ipairs(HOLDS) do
					hold:CreateButton(notify.FormatCooldown(seconds), function()
						draft.hold = seconds
						RenderForm()
					end)
				end
			end
		end)
	end)
	if #chips > 0 and x + add:GetWidth() <= RowRight() then
		add:SetPoint("TOPLEFT", form.content, "TOPLEFT", x + 4, y - extra)
	elseif #chips > 0 then
		extra = extra + WRAP
		AtRow(add, y - extra)
	else
		AtRow(add, y)
		Hint("Any time, anywhere, any character", add)
	end
	y = y - extra - ROW

	-- Typing a zone: a box (with Here) until it's saved.
	if draft.zoneTyping then
		FieldLabel("Zone", y)
		local zoneBox = AtRow(TextBox("zone", 220, nil, false, "A zone or subzone", notify.SuggestZone), y)
		SmallButton("Here", function()
			local zone = GetSubZoneText()
			zoneBox:SetText(zone ~= "" and zone or GetRealZoneText() or "")
		end):SetPoint("LEFT", zoneBox, "RIGHT", 8, 0)
		y = y - ROW
	end
	return y
end

function RenderForm()
	formPool:ReleaseAll()
	form.boxes = {}
	form.title:SetText(editingID and "Edit Notification" or "New Notification")
	local triggerType = notify.Type(draft.type)

	-- The notification read back in words, as it's built.
	form.sentence:SetText(notify.Sentence(draft))
	form.summary:SetHeight(form.sentence:GetStringHeight() + 20)

	local y = -4
	y = Section("Watch For", y)
	FieldLabel("Trigger", y)
	local typeChips = {}
	for _, each in ipairs(notify.Types()) do
		table.insert(typeChips, { each.name, draft.type == each.key, function()
			if draft.type ~= each.key then
				local fresh = notify.New(each.key)
				for _, key in ipairs({ "cooldown", "zone", "character", "conditions", "note", "sound" }) do
					fresh[key] = draft[key]
				end
				draft = fresh
			end
		end, each.tip })
	end
	ChipRow(typeChips, y)
	y = y - ROW - 4
	for _, field in ipairs(triggerType.fields) do
		y = RenderField(field, triggerType, y)
	end

	y = Section("Only When", y - 10)
	y = RenderOnlyWhen(triggerType, y)

	y = Section("Alert", y - 10)
	FieldLabel("Fires", y)
	local _, _, x = ChipRow({
		{ "Once", draft.once, function() draft.once = true end, "Fires once, then moves to Done, where you can re-arm it." },
		triggerType.state
			and { "Each Time", not draft.once, function() draft.once = false end, "Fires each time it becomes true (after it has been false)." }
			or { "Every Time", not draft.once, function() draft.once = false end, "Fires every time it happens." },
	}, y)
	-- Every time: how soon it may fire again.
	if not draft.once then
		local again = formPool:Acquire("hint", function()
			return MakeLabel(form.content, "", "GameFontDisableSmall")
		end)
		again:SetText("at most every")
		again:SetPoint("TOPLEFT", form.content, "TOPLEFT", x + 8, y - 5)
		local cooldowns = {}
		for _, seconds in ipairs(COOLDOWNS) do
			table.insert(cooldowns, { seconds, notify.FormatCooldown(seconds) })
		end
		ChoiceSelect(90, function()
			return draft.cooldown or notify.DEFAULT_COOLDOWN
		end, function(seconds)
			draft.cooldown = seconds
		end, cooldowns):SetPoint("LEFT", again, "RIGHT", 8, 0)
	end
	y = y - ROW

	FieldLabel("Sound", y)
	form.sound:ClearAllPoints()
	AtRow(form.sound, y)
	form.sound:Refresh()
	y = y - ROW

	-- How long its card shows: a slider for its own time, or Default (Alerts' setting).
	FieldLabel("Shown For", y)
	local slider = form.showFor
	slider:ClearAllPoints()
	AtRow(slider, y + 4)
	slider.ready = false -- no saving while Init sets it
	slider:Init(draft.showFor or ns.toast.DefaultDuration(), SHOW_FOR_MIN, SHOW_FOR_MAX, SHOW_FOR_MAX - SHOW_FOR_MIN, {
		[MinimalSliderWithSteppersMixin.Label.Right] = function(value)
			return math.floor(value + 0.5) .. "s"
		end,
	})
	slider:SetAlpha(draft.showFor and 1 or 0.5)
	slider.ready = true
	slider:Show()
	form.defaultTime = ChipRow({
		{ "Default (" .. ns.toast.DefaultDuration() .. "s)", draft.showFor == nil, function()
			draft.showFor = nil
		end, "Use the time set in the Alerts & Toasts options (for every alert). Move the slider for this notification's own." },
	}, y, nil, 260)
	y = y - ROW

	FieldLabel("Note", y)
	local note = AtRow(TextBox("note", 340, nil, false, "Shown on the alert: why you wanted to know"), y)
	SmallButton("Preview Alert", function()
		ReadBoxes()
		notify.PreviewAlert(draft)
	end):SetPoint("LEFT", note, "RIGHT", 8, 0)
	y = y - ROW

	form.content:SetHeight(-y + PAD)
end

------------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------------

-- A row's buttons (Edit / Re-arm, Delete): shown while the mouse is on the row, so the list
-- reads calmly.
local function RowButton(row, key, label, onClick)
	local button = row[key]
	if not button then
		button = UI.CreateFlatButton(row, label, 22)
		button:SetWidth(button.text:GetStringWidth() + 22)
		button:SetScript("OnClick", function(self)
			self.onClick(self:GetParent().rule)
		end)
		button:HookScript("OnLeave", function(self)
			self:GetParent():UpdateHover()
		end)
		row[key] = button
	end
	button.onClick = onClick
	return button
end

local function AcquireRow(content)
	return pool:Acquire("row", function()
		-- Like a small alert card: a mood bar, the picture, an eyebrow (its kind), the
		-- notification in words, and how it fires.
		local row = CreateFrame("Button", nil, content)
		row:SetHeight(ROW_HEIGHT)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 1, 1, 0.03)
		local highlight = row:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.04)
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetPoint("TOPLEFT")
		row.bar:SetPoint("BOTTOMLEFT")
		row.bar:SetWidth(3)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(34, 34)
		row.icon:SetPoint("LEFT", 14, 0)
		row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.remove = RowButton(row, "remove", "Delete", function(rule)
			notify.Remove(rule.id)
		end)
		row.remove:SetPoint("RIGHT", -10, 0)
		row.action = RowButton(row, "action", "", nil)
		row.action:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
		row.last = MakeLabel(row, "", "GameFontDisableSmall")
		row.last:SetPoint("TOPRIGHT", -12, -10)
		row.last:SetJustifyH("RIGHT")
		row.eyebrow = MakeLabel(row, "", "GameFontNormalSmall")
		row.eyebrow:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 12, 2)
		row.text = MakeLabel(row, "", "GameFontHighlight")
		row.text:SetPoint("TOPLEFT", row.eyebrow, "BOTTOMLEFT", 0, -3)
		row.text:SetPoint("RIGHT", -150, 0)
		row.text:SetWordWrap(false)
		row.where = MakeLabel(row, "", "GameFontDisableSmall")
		row.where:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -3)
		row.where:SetPoint("RIGHT", -150, 0)
		row.where:SetWordWrap(false)
		function row:UpdateHover()
			local hovered = self:IsMouseOver()
			self.action:SetShown(hovered)
			self.remove:SetShown(hovered)
			self.last:SetShown(not hovered)
		end
		row:SetScript("OnEnter", row.UpdateHover)
		row:SetScript("OnLeave", row.UpdateHover)
		row:SetScript("OnClick", function(self)
			if not self.rule.done then
				OpenForm(self.rule)
			end
		end)
		return row
	end)
end

-- "13:29" today, else the day too.
local function Ago(timestamp)
	return timestamp and When(timestamp) or ""
end

local function FillRow(row, rule)
	row.rule = rule
	local triggerType = notify.Type(rule.type)
	local mood = UI.ACCENT
	if triggerType and triggerType.Mood then
		mood = ns.toast.MOODS[triggerType.Mood(rule)] or mood
	end
	local faded = rule.done or not notify.ForMe(rule)
	row.bar:SetColorTexture(mood[1], mood[2], mood[3], faded and 0.4 or 1)
	row.icon:SetTexture(triggerType and triggerType.Icon and triggerType.Icon(rule) or "Interface\\Icons\\INV_Misc_QuestionMark")
	row.icon:SetDesaturated(faded)
	row.eyebrow:SetText((triggerType and triggerType.name or "?"):upper())
	row.eyebrow:SetTextColor(mood[1], mood[2], mood[3], faded and 0.6 or 1)
	-- The notification in words (what was picked in gold), its first letter capitalised.
	local sentence = triggerType and triggerType.Sentence and triggerType.Sentence(rule) or (notify.Describe(rule))
	sentence = sentence:gsub("^(|c%x%x%x%x%x%x%x%x)?(%a)", function(color, letter)
		return (color or "") .. letter:upper()
	end)
	row.text:SetText(sentence)
	row.text:SetAlpha(faded and 0.6 or 1)
	local _, where = notify.Describe(rule)
	if rule.done then
		where = "Fired " .. Ago(rule.firedAt) .. (rule.fired and (": " .. rule.fired) or "")
	end
	if not notify.ForMe(rule) then
		where = where .. "  |cffff6060not this character|r"
	end
	row.where:SetText(where)
	row.last:SetText(not rule.done and rule.firedAt and ("last " .. Ago(rule.firedAt)) or "")
	row.action.text:SetText(rule.done and "Re-arm" or "Edit")
	row.action:SetWidth(row.action.text:GetStringWidth() + 22)
	row.action.onClick = rule.done and function(each)
		notify.Rearm(each.id)
	end or OpenForm
	row:UpdateHover()
end

local function Message(content, text, y)
	local message = pool:Acquire("message", function()
		local fontString = MakeLabel(content, "", "GameFontDisable")
		fontString:SetSpacing(3)
		return fontString
	end)
	message:SetText(text)
	message:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + 2, y)
	message:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
end

function Render()
	if not (frame and frame:IsShown()) then
		return
	end
	local editing = draft ~= nil
	form:SetShown(editing)
	listPanel:SetShown(not editing)
	if editing then
		RenderForm()
		return
	end
	pool:ReleaseAll()
	local active, done = Counts()
	tabChips.active.text:SetText(string.format("Active (%d)", active))
	tabChips.done.text:SetText(string.format("Done (%d)", done))
	for key, chip in pairs(tabChips) do
		chip:SetWidth(chip.text:GetStringWidth() + 22)
		chip:SetSelected(key == view)
	end

	local content = scroll.content
	local width = content:GetWidth() - 2 * PAD
	local y, shown = -PAD, 0
	for _, rule in ipairs(notify.Rules()) do
		if (rule.done == true) == (view == "done") then
			shown = shown + 1
			local row = AcquireRow(content)
			row:SetWidth(width)
			row:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, y)
			FillRow(row, rule)
			y = y - ROW_HEIGHT - 4
		end
	end
	if shown == 0 then
		Message(content, view == "done" and "Nothing has fired yet. Notifications that fire once wait here, to re-arm." or HELP, y - 4)
		y = y - 120
	end
	content:SetHeight(-y + PAD)
	scroll:SetScroll(0)
	clearDone:SetShown(view == "done" and done > 0)
	footerLeft:SetText(view == "done" and "Re-arm one to wait for it again" or "Click one to edit it; point at one for more")
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------

local function CreateWindow()
	frame = UI.CreateWindow("NraKitNotifyFrame", "Notifications", WIDTH, HEIGHT, 0, "notify")
	local body = frame.body

	-- The list: Active / Done, New Notification.
	listPanel = CreateFrame("Frame", nil, body)
	listPanel:SetAllPoints()
	local anchor
	for _, key in ipairs({ "active", "done" }) do
		local chip = UI.CreateFlatButton(listPanel, "", 22)
		chip.viewKey = key
		chip:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			view = self.viewKey
			Render()
		end)
		if anchor then
			chip:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
		else
			chip:SetPoint("TOPLEFT", PAD, -PAD)
		end
		tabChips[key] = chip
		anchor = chip
	end
	newButton = UI.CreateFlatButton(listPanel, "New Notification", 22)
	newButton:SetWidth(newButton.text:GetStringWidth() + 26)
	newButton:SetSelected(true)
	newButton:SetPoint("TOPRIGHT", -PAD, -PAD)
	-- Still in beta: said where it's used, not just in the settings.
	if ns:IsBeta("notify") then
		UI.CreateBetaBadge(listPanel):SetPoint("RIGHT", newButton, "LEFT", -10, 0)
	end
	newButton:SetScript("OnClick", function()
		OpenForm(nil)
	end)

	local topLine = listPanel:CreateTexture(nil, "BORDER")
	topLine:SetColorTexture(unpack(UI.EDGE))
	topLine:SetPoint("TOPLEFT", 0, -TOP_HEIGHT)
	topLine:SetPoint("TOPRIGHT", 0, -TOP_HEIGHT)
	topLine:SetHeight(1)

	scroll = UI.CreateScrollArea(listPanel)
	scroll:SetPoint("TOPLEFT", 0, -TOP_HEIGHT - 1)
	scroll:SetPoint("BOTTOMRIGHT", -13, FOOTER_HEIGHT + 1)
	scroll.content:SetWidth(WIDTH - 15)

	local footer = CreateFrame("Frame", nil, listPanel)
	footer:SetPoint("BOTTOMLEFT")
	footer:SetPoint("BOTTOMRIGHT")
	footer:SetHeight(FOOTER_HEIGHT)
	UI.AddLine(footer, "TOP")
	footerLeft = MakeLabel(footer, "", "GameFontDisableSmall")
	footerLeft:SetPoint("LEFT", PAD, 0)
	clearDone = UI.CreateFlatButton(footer, "Clear Done", 22)
	clearDone:SetWidth(clearDone.text:GetStringWidth() + 22)
	clearDone:SetPoint("RIGHT", -PAD, 0)
	clearDone:SetScript("OnClick", notify.ClearDone)

	-- The form, in the list's place while adding or editing.
	form = CreateFrame("Frame", nil, body)
	form:SetAllPoints()
	form:Hide()
	form.title = MakeLabel(form, "", "GameFontNormalLarge")
	form.title:SetPoint("TOPLEFT", PAD + 4, -PAD - 2)
	form.title:SetTextColor(unpack(UI.ACCENT))
	-- The notification in words, in a panel under the title (as tall as its text).
	local summary = CreateFrame("Frame", nil, form)
	summary:SetPoint("TOPLEFT", PAD, -PAD - 28)
	summary:SetPoint("RIGHT", -PAD, 0)
	local summaryBg = summary:CreateTexture(nil, "BACKGROUND")
	summaryBg:SetAllPoints()
	summaryBg:SetColorTexture(1, 1, 1, 0.04)
	local summaryBar = summary:CreateTexture(nil, "ARTWORK")
	summaryBar:SetPoint("TOPLEFT")
	summaryBar:SetPoint("BOTTOMLEFT")
	summaryBar:SetWidth(3)
	summaryBar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.8)
	form.sentence = MakeLabel(summary, "", "GameFontHighlight")
	form.sentence:SetPoint("TOPLEFT", 14, -10)
	form.sentence:SetPoint("RIGHT", -14, 0)
	form.sentence:SetSpacing(3)
	form.summary = summary
	-- The fields scroll (a Value with three lines is taller than the window); Save stays put.
	local formScroll = UI.CreateScrollArea(form)
	formScroll:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", -PAD, -10)
	formScroll:SetPoint("BOTTOMRIGHT", -13, PAD + 34)
	formScroll.content:SetWidth(WIDTH - 15)
	form.scroll, form.content = formScroll, formScroll.content
	-- Shown For's slider (made once; RenderForm places it).
	form.showFor = CreateFrame("Frame", nil, form.content, "MinimalSliderWithSteppersTemplate")
	form.showFor:SetSize(240, 30)
	form.showFor:Hide()
	function form.showFor.onValueChanged(value)
		if not form.showFor.ready or not draft then
			return
		end
		value = math.floor(value + 0.5)
		if draft.showFor ~= value then
			-- Its own time now (not redrawing the form: that would stop the drag).
			draft.showFor = value
			form.showFor:SetAlpha(1)
			if form.defaultTime then
				form.defaultTime:SetSelected(false)
			end
		end
	end
	form.showFor:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
		form.showFor.onValueChanged(value)
	end, form.showFor)
	-- Its own sound, or Default (the one in Notify's options).
	form.sound = UI.CreateSoundSelect(form.content, {
		width = 220,
		get = function()
			return draft and draft.sound or "default"
		end,
		set = function(value)
			draft.sound = value ~= "default" and value or nil
			ns.sounds.Play(value == "default" and ns:GetValue("notifySoundChoice") or value)
		end,
		defaultLabel = function()
			return "Default (" .. ns.sounds.Label(ns:GetValue("notifySoundChoice") or "kit:RAID_WARNING") .. ")"
		end,
		resolveDefault = function()
			return ns:GetValue("notifySoundChoice") or "kit:RAID_WARNING"
		end,
	})
	form.error = MakeLabel(form, "", "GameFontNormal")
	form.error:SetTextColor(1, 0.3, 0.3)
	form.error:SetPoint("BOTTOMLEFT", PAD + 4, PAD + 6)
	local save = UI.CreateFlatButton(form, "Save", 26)
	save:SetWidth(90)
	save:SetSelected(true)
	save:SetPoint("BOTTOMRIGHT", -PAD, PAD)
	save:SetScript("OnClick", Save)
	local cancel = UI.CreateFlatButton(form, "Cancel", 26)
	cancel:SetWidth(90)
	cancel:SetPoint("RIGHT", save, "LEFT", -6, 0)
	cancel:SetScript("OnClick", CloseForm)

	frame:HookScript("OnShow", Render)
	frame:HookScript("OnHide", function()
		draft, editingID = nil, nil -- an unsaved form isn't kept
		if notify.StopAuraSuggestions then
			notify.StopAuraSuggestions()
		end
		notify.ReleaseSuggestions()
	end)
	notify.onChanged = Render
end

-- Toggles the window (or just shows it, with `show`). While Notify is off: the page saying so.
function ns:OpenNotify(show)
	if not ns:IsModuleEnabled("notify") then
		UI.ShowTab("notify")
		return
	end
	if not frame then
		CreateWindow()
	end
	if show then
		frame:Show()
		Render()
	else
		frame:SetShown(not frame:IsShown())
	end
end

UI.RegisterTab({
	key = "notify", label = "Notifications", menuLabel = "Notifications", order = 7.5, frameName = "NraKitNotifyFrame",
	open = function()
		ns:OpenNotify(true)
	end,
	module = "notify",
})

ns:AddOptionsButton("notify", "Open Notifications", "Your notifications: add, edit and re-arm them (/nra notify).", function()
	ns:OpenNotify(true)
end)
