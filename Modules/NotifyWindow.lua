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
local ROW_HEIGHT = 46
local TOP_HEIGHT = 44
local FOOTER_HEIGHT = 30
local LABEL_WIDTH = 100
local FIELD_GAP = 31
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

-- The form's widgets all live in its scroll area's content (form.content).
local function TextBox(fieldKey, width, target, numeric)
	local box = formPool:Acquire("box", function()
		local editBox = CreateFrame("EditBox", nil, form.content, "InputBoxTemplate")
		editBox:SetHeight(22)
		editBox:SetAutoFocus(false)
		editBox:SetMaxLetters(120)
		editBox:SetScript("OnEnterPressed", editBox.ClearFocus)
		editBox:SetScript("OnEscapePressed", editBox.ClearFocus)
		return editBox
	end)
	box.fieldKey, box.target, box.numeric = fieldKey, target or draft, numeric
	box:SetWidth(width)
	local value = box.target[fieldKey]
	box:SetText(value ~= nil and tostring(value) or "")
	table.insert(form.boxes, box)
	return box
end

local function Chip(label, selected, onClick, tip)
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
		return button
	end)
	chip.text:SetText(label)
	chip:SetWidth(chip.text:GetStringWidth() + 22)
	chip:SetSelected(selected)
	chip.onClick, chip.tip = onClick, tip
	return chip
end

local function FieldLabel(text, y)
	local label = formPool:Acquire("label", function()
		return MakeLabel(form.content, "", "GameFontNormal")
	end)
	label:SetText(text)
	label:SetPoint("TOPLEFT", form.content, "TOPLEFT", PAD + 4, y - 4)
	return label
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

-- A row of chips at y (after `after`, if given); each { label, selected, onClick, tip }.
local function ChipRow(chips, y, after)
	local anchor = after
	for _, each in ipairs(chips) do
		local chip = Chip(each[1], each[2], each[3], each[4])
		if anchor then
			chip:SetPoint("LEFT", anchor, "RIGHT", anchor == after and 8 or 4, 0)
		else
			AtRow(chip, y)
		end
		anchor = chip
	end
	return anchor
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

-- Fires: how often a state trigger (something becomes true) or an event trigger fires again.
local HOLDS = { { 0, "At Once" }, { 3, "3s" }, { 10, "10s" }, { 30, "30s" }, { 60, "1 min" } }

-- A Value trigger's lines: each a value, at least or at most, an amount (and what it's about).
local function RenderLines(field, triggerType, y)
	draft.lines = draft.lines or {}
	local values = {}
	for _, value in ipairs(triggerType.values) do
		table.insert(values, { value.key, value.label })
	end
	local byKey = {}
	for _, value in ipairs(triggerType.values) do
		byKey[value.key] = value
	end
	for index, line in ipairs(draft.lines) do
		local value = byKey[line.value] or triggerType.values[1]
		if index > 1 then
			FieldLabel("and", y)
		end
		local select = AtRow(ChoiceSelect(170, function()
			return line.value
		end, function(key)
			if line.value ~= key then
				line.value, line.param, line.paramID = key, nil, nil
				line.amount = byKey[key].defaultAmount or line.amount
			end
		end, values), y)
		local anchor = ChipRow({
			{ "At Least", line.op ~= "atMost", function() line.op = "atLeast" end },
			{ "At Most", line.op == "atMost", function() line.op = "atMost" end },
		}, y, select)
		if value.choices then
			anchor = ChoiceSelect(110, function()
				return line.amount
			end, function(amount)
				line.amount = amount
			end, value.choices)
		else
			anchor = TextBox("amount", 60, line, true)
		end
		anchor:SetPoint("LEFT", select, "RIGHT", 150, 0)
		if value.param then
			local param = TextBox("param", 140, line)
			param:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
			param.tooltip = value.param.hint
			anchor = param
			Hint(value.param.label, param):SetPoint("LEFT", param, "RIGHT", 6, 0)
		end
		if #draft.lines > 1 then
			local remove = SmallButton("Remove", function()
				ReadBoxes()
				table.remove(draft.lines, index)
				RenderForm()
			end)
			remove:SetPoint("TOPRIGHT", form.content, "TOPRIGHT", -PAD, y)
		end
		y = y - FIELD_GAP
	end
	if #draft.lines < (field.max or 3) then
		local addLine = AtRow(SmallButton("Add Line", function()
			ReadBoxes()
			table.insert(draft.lines, triggerType.NewLine())
			RenderForm()
		end), y)
		Hint("All the lines must be true at once", addLine)
		y = y - FIELD_GAP
	end
	return y
end

-- One of the trigger's own fields at y; returns the next y.
local function RenderField(field, triggerType, y)
	if field.showIf and not field.showIf(draft) then
		return y
	end
	FieldLabel(field.label, y)
	if field.kind == "text" then
		local box = AtRow(TextBox(field.key, 220), y, 6)
		local after = box
		if field.target then
			local useTarget = SmallButton("Use Target", function()
				local name = UnitExists("target") and UnitName("target")
				if name and not (issecretvalue and issecretvalue(name)) then
					local _, surname = UnitName("target")
					if surname and not (issecretvalue and issecretvalue(surname)) and surname ~= "" then
						name = name .. " " .. surname
					end
					box:SetText(name)
				end
			end)
			useTarget:SetPoint("LEFT", box, "RIGHT", 8, 0)
			after = useTarget
		end
		Hint(field.hint or "", after)
	elseif field.kind == "chips" then
		-- Several of them: each on or off.
		draft[field.key] = draft[field.key] or {}
		local chips = {}
		for _, choice in ipairs(field.choices) do
			table.insert(chips, { choice.label, draft[field.key][choice.key] == true, function()
				draft[field.key][choice.key] = not draft[field.key][choice.key] or nil
			end, choice.tip })
		end
		ChipRow(chips, y)
	elseif field.kind == "radio" then
		-- One of them: { value, label, tip? }.
		local chips = {}
		for _, choice in ipairs(field.choices) do
			table.insert(chips, { choice[2], draft[field.key] == choice[1], function()
				draft[field.key] = choice[1]
			end, choice[3] })
		end
		ChipRow(chips, y)
	elseif field.kind == "examples" then
		-- Ready-made: picking one fills in the form.
		local chips = {}
		for _, example in ipairs(field.choices) do
			table.insert(chips, { example.label, false, function()
				draft.from, draft.text, draft.channels = nil, example.text, Copy(example.channels)
			end, "Fills in: \"" .. example.text .. "\" in System messages." })
		end
		Hint(field.hint or "", ChipRow(chips, y))
	elseif field.kind == "lines" then
		return RenderLines(field, triggerType, y)
	end
	return y - FIELD_GAP
end

function RenderForm()
	formPool:ReleaseAll()
	form.boxes = {}
	form.title:SetText(editingID and "Edit Notification" or "New Notification")
	local triggerType = notify.Type(draft.type)
	local y = -6

	-- What to watch for: one chip per trigger type.
	FieldLabel("Trigger", y)
	local typeChips = {}
	for _, each in ipairs(notify.Types()) do
		table.insert(typeChips, { each.name, draft.type == each.key, function()
			if draft.type ~= each.key then
				local fresh = notify.New(each.key)
				for _, key in ipairs({ "once", "cooldown", "hold", "zone", "character", "conditions", "note", "sound" }) do
					fresh[key] = draft[key]
				end
				draft = fresh
			end
		end, each.tip })
	end
	ChipRow(typeChips, y)
	y = y - FIELD_GAP - 6

	for _, field in ipairs(triggerType.fields) do
		y = RenderField(field, triggerType, y)
	end

	-- Only when: the conditions chosen, as chips (click one to remove it), then Add Condition.
	y = y - 6
	FieldLabel("Only When", y)
	draft.conditions = draft.conditions or {}
	local conditionChips = {}
	for _, condition in ipairs(notify.CONDITIONS) do
		local wanted = draft.conditions[condition.key]
		if wanted ~= nil then
			table.insert(conditionChips, { wanted and condition.yes or condition.no, true, function()
				draft.conditions[condition.key] = nil
			end, "Click to remove." })
		end
	end
	local lastChip = ChipRow(conditionChips, y)
	local add = SmallButton("Add Condition", function(self)
		ReadBoxes()
		MenuUtil.CreateContextMenu(self, function(_, root)
			root:CreateTitle("Only when...")
			for _, condition in ipairs(notify.CONDITIONS) do
				for _, value in ipairs({ true, false }) do
					root:CreateButton(value and condition.yes or condition.no, function()
						draft.conditions[condition.key] = value
						RenderForm()
					end)
				end
			end
		end)
	end)
	if lastChip then
		add:SetPoint("LEFT", lastChip, "RIGHT", 8, 0)
	else
		AtRow(add, y)
		Hint("Any time", add)
	end
	y = y - FIELD_GAP

	FieldLabel("Fires", y)
	if triggerType.state then
		ChipRow({
			{ "Once", draft.once, function() draft.once = true end, "Fires the first time it becomes true, then moves to Done, where you can re-arm it." },
			{ "Each Time It Becomes True", not draft.once, function() draft.once = false end, "Fires when it becomes true, and again once it has been false and is true again." },
		}, y)
	else
		ChipRow({
			{ "Once", draft.once, function() draft.once = true end, "Fires once, then moves to Done, where you can re-arm it." },
			{ "Every Time", not draft.once, function() draft.once = false end, "Fires every time, but not again until the time you pick has passed." },
		}, y)
	end
	y = y - FIELD_GAP

	-- Something that becomes true: only once it has stayed true this long.
	if triggerType.state then
		FieldLabel("For at Least", y)
		local chips = {}
		for _, hold in ipairs(HOLDS) do
			table.insert(chips, { hold[2], (draft.hold or 0) == hold[1], function()
				draft.hold = hold[1] > 0 and hold[1] or nil
			end })
		end
		Hint("So a moment's flicker doesn't fire it", ChipRow(chips, y))
		y = y - FIELD_GAP
	end

	-- Every time: how soon it may fire again.
	if not draft.once then
		FieldLabel("Again After", y)
		local current = draft.cooldown or notify.DEFAULT_COOLDOWN
		local chips = {}
		for _, seconds in ipairs(COOLDOWNS) do
			table.insert(chips, { notify.FormatCooldown(seconds), current == seconds, function()
				draft.cooldown = seconds
			end })
		end
		ChipRow(chips, y)
		y = y - FIELD_GAP
	end

	FieldLabel("Only In Zone", y)
	local zoneBox = AtRow(TextBox("zone", 220), y, 6)
	local here = SmallButton("Here", function()
		local zone = GetSubZoneText and GetSubZoneText()
		if not zone or zone == "" then
			zone = GetRealZoneText and GetRealZoneText()
		end
		zoneBox:SetText(zone or "")
	end)
	here:SetPoint("LEFT", zoneBox, "RIGHT", 8, 0)
	Hint("A zone or subzone; empty for anywhere", here)
	y = y - FIELD_GAP

	FieldLabel("Characters", y)
	local me = ns:PlayerName() or "this character"
	ChipRow({
		{ "All", not draft.character, function() draft.character = nil end },
		{ "Only " .. me, draft.character ~= nil, function() draft.character = me end },
	}, y)
	y = y - FIELD_GAP - 6

	FieldLabel("Note", y)
	local noteBox = AtRow(TextBox("note", 300), y, 6)
	Hint("Shown on the alert, e.g. why you wanted to know", noteBox)
	y = y - FIELD_GAP

	FieldLabel("Sound", y)
	form.sound:ClearAllPoints()
	AtRow(form.sound, y)
	form.sound:Refresh()
	y = y - FIELD_GAP

	form.content:SetHeight(-y + PAD)
end

------------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------------

local function RowButton(row, key, label, onClick)
	local button = row[key]
	if not button then
		button = UI.CreateFlatButton(row, label, 22)
		button:SetWidth(button.text:GetStringWidth() + 22)
		button:SetScript("OnClick", function(self)
			self.onClick(self:GetParent().rule)
		end)
		row[key] = button
	end
	button.onClick = onClick
	return button
end

local function AcquireRow(content)
	return pool:Acquire("row", function()
		local row = CreateFrame("Button", nil, content)
		row:SetHeight(ROW_HEIGHT)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		local highlight = row:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.05)
		row.remove = RowButton(row, "remove", "Delete", function(rule)
			notify.Remove(rule.id)
		end)
		row.remove:SetPoint("RIGHT", -8, 0)
		row.action = RowButton(row, "action", "", nil)
		row.action:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
		row.text = MakeLabel(row, "")
		row.text:SetPoint("TOPLEFT", 12, -7)
		row.text:SetPoint("RIGHT", row.action, "LEFT", -12, 0)
		row.text:SetWordWrap(false)
		row.where = MakeLabel(row, "", "GameFontDisableSmall")
		row.where:SetPoint("BOTTOMLEFT", 12, 8)
		row.where:SetPoint("RIGHT", row.action, "LEFT", -12, 0)
		row.where:SetWordWrap(false)
		row:SetScript("OnClick", function(self)
			if not self.rule.done then
				OpenForm(self.rule)
			end
		end)
		return row
	end)
end

local function FillRow(row, rule, index)
	row.rule = rule
	row.bg:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.03 or 0)
	local text, where = notify.Describe(rule)
	row.text:SetText(text)
	row.text:SetTextColor(unpack(rule.done and UI.TEXT or UI.GOLD))
	if rule.done then
		where = "Fired " .. When(rule.firedAt) .. (rule.fired and (": " .. rule.fired) or "")
	elseif rule.firedAt then
		where = where .. " · last " .. When(rule.firedAt)
	end
	if not notify.ForMe(rule) then
		where = where .. " |cffff6060(not this character)|r"
	end
	row.where:SetText(where)
	row.action.text:SetText(rule.done and "Re-arm" or "Edit")
	row.action:SetWidth(row.action.text:GetStringWidth() + 22)
	row.action.onClick = rule.done and function(each)
		notify.Rearm(each.id)
	end or OpenForm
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
			FillRow(row, rule, shown)
			y = y - ROW_HEIGHT
		end
	end
	if shown == 0 then
		Message(content, view == "done" and "Nothing has fired yet. Notifications that fire once wait here, to re-arm." or HELP, y - 4)
		y = y - 120
	end
	content:SetHeight(-y + PAD)
	scroll:SetScroll(0)
	clearDone:SetShown(view == "done" and done > 0)
	footerLeft:SetText(view == "done" and "Re-arm one to wait for it again" or "Click one to edit it")
end

------------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------------

local function CreateWindow()
	frame = UI.CreateWindow("NraKitNotifyFrame", "Notify", WIDTH, HEIGHT, 0, "notify")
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
	-- The fields scroll (a Value with three lines is taller than the window); Save stays put.
	local formScroll = UI.CreateScrollArea(form)
	formScroll:SetPoint("TOPLEFT", 0, -PAD - 30)
	formScroll:SetPoint("BOTTOMRIGHT", -13, PAD + 34)
	formScroll.content:SetWidth(WIDTH - 15)
	form.scroll, form.content = formScroll, formScroll.content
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
	key = "notify", label = "Notify", menuLabel = "Notify", order = 7.5, frameName = "NraKitNotifyFrame",
	open = function()
		ns:OpenNotify(true)
	end,
	module = "notify",
})

ns:AddOptionsButton("notify", "Open Notify", "Your notifications: add, edit and re-arm them (/nra notify).", function()
	ns:OpenNotify(true)
end)
